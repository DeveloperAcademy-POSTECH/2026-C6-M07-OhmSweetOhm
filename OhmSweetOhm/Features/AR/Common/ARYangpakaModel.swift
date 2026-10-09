import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

private func arFootStepAngle(at progress: Float) -> Float {
    let phase = progress - floor(progress)
    func eased(_ value: Float) -> Float {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    if phase < 0.30 {
        return -0.32 + 1.10 * eased(phase / 0.30)
    }
    if phase < 0.46 {
        return 0.78 - 0.60 * eased((phase - 0.30) / 0.16)
    }
    if phase < 0.82 {
        return 0.18 - 0.50 * eased((phase - 0.46) / 0.36)
    }
    return -0.32
}

extension ARCameraView.Coordinator {
    func loadSheep() {
        guard
            sheepContainer == nil,
            let sceneView
        else { return }

        let modelNames = ["Yangpaka", "Sheep"]
        var loadedModel: SCNNode?
        for name in modelNames {
            guard let url = Bundle.main.url(forResource: name, withExtension: "usdz") else {
                continue
            }
            if name == "Yangpaka" {
                // SCNReferenceNode loads a second bone tree for this skinned USDZ.
                // Loading the scene itself preserves bone identity in SCNSkinner.
                guard let scene = SCNSceneSource(url: url, options: nil)?.scene(options: nil),
                      let candidate = scene.rootNode.childNodes.first else { continue }
                let joints = ["head", "arm_L", "arm_R", "foot_L", "foot_R", "ear_L", "ear_R"]
                guard joints.allSatisfy({ candidate.childNode(withName: $0, recursively: true) != nil }),
                      hasConnectedYangpakaRig(candidate) else {
                    continue
                }
                prepareYangpakaSceneKitModel(candidate)
                isYangpakaModel = true
                // The USD root already carries Blender Z-up → SceneKit Y-up.
                // Measure bounds on an identity parent, not in that root's local Z-up axes.
                let uprightModel = SCNNode()
                uprightModel.name = "YangpakaUprightModel"
                uprightModel.addChildNode(candidate)
                loadedModel = uprightModel
            } else {
                guard let candidate = SCNReferenceNode(url: url) else { continue }
                candidate.load()
                loadedModel = candidate
            }
            break
        }
        guard let referenceNode = loadedModel else { return }

        let bounds = referenceNode.boundingBox
        let width = bounds.max.x - bounds.min.x
        let height = bounds.max.y - bounds.min.y
        let depth = bounds.max.z - bounds.min.z
        let largestExtent = max(width, height, depth)
        let scale: Float = largestExtent > 0 ? 0.5 / largestExtent : 1

        referenceNode.scale = SCNVector3(scale, scale, scale)
        referenceNode.position = SCNVector3(
            -((bounds.min.x + bounds.max.x) * 0.5) * scale,
            -(bounds.min.y * scale),
            -((bounds.min.z + bounds.max.z) * 0.5) * scale
        )

        let container = SCNNode()
        container.name = "ARSheepContainer"
        container.isHidden = true
        container.addChildNode(referenceNode)
        sceneView.scene.rootNode.addChildNode(container)
        sheepContainer = container
        curiousNode = referenceNode.childNode(
            withName: "Head",
            recursively: true
        ) ?? referenceNode.childNode(
            withName: "Face",
            recursively: true
        )
        curiousNodeBaseTransform = curiousNode?.transform
        prepareWalkAnimation(in: referenceNode)
        modelBaseTransform = referenceNode.transform
        setEating(isEatingRequested)
        schedulePlacement()
    }
    func hasConnectedYangpakaRig(_ model: SCNNode) -> Bool {
        guard let foot = model.childNode(withName: "foot_L", recursively: true),
              let body = model.childNode(withName: "model_part1", recursively: true),
              let skinner = body.skinner else { return false }
        return skinner.bones.contains(where: { $0 === foot })
    }
    func prepareYangpakaSceneKitModel(_ model: SCNNode) {
        // SceneKit's skinner retains the bone objects when their names change.
        // Keep the existing AR actions targeting the same semantic joints.
        let names = [
            "head": "Head", "arm_L": "Arm_L", "arm_R": "Arm_R",
            "foot_L": "Foot_L", "foot_R": "Foot_R",
            "ear_L": "Ear_L", "ear_R": "Ear_R"
        ]
        for (joint, actionName) in names {
            model.childNode(withName: joint, recursively: true)?.name = actionName
        }
        model.enumerateChildNodes { node, _ in
            if let morpher = node.morpher,
               morpher.targets.contains(where: { ($0.name ?? "").contains("Blink_L") }) {
                yangpakaEyeMorpher = morpher
                yangpakaEyeTargets = Dictionary(
                    uniqueKeysWithValues: morpher.targets.enumerated().compactMap { index, target in
                        guard let name = target.name else { return nil }
                        return (name, index)
                    }
                )
                yangpakaEyeAnimationStart = CACurrentMediaTime()
            }
            guard let geometry = node.geometry else { return }
            for material in geometry.materials {
                let name = (material.name ?? "")
                    .lowercased()
                    .replacingOccurrences(of: "_", with: " ")
                if name.contains("emitter wool")
                    || name.contains("soft cream wool")
                    || name.contains("boucle") {
                    material.diffuse.contents = UIColor(
                        red: 0.98, green: 0.97, blue: 0.94, alpha: 1
                    )
                }
            }
        }
    }
    func updateYangpakaEyes() {
        guard let morpher = yangpakaEyeMorpher else { return }
        let elapsed = CACurrentMediaTime() - yangpakaEyeAnimationStart
        let phase = Float((elapsed + 2).truncatingRemainder(dividingBy: 3.8))
        let blink: Float
        if phase < 0.10 {
            blink = phase / 0.10
        } else if phase < 0.24 {
            blink = 1
        } else if phase < 0.40 {
            blink = 1 - (phase - 0.24) / 0.16
        } else {
            blink = 0
        }
        for (name, index) in yangpakaEyeTargets {
            let weight: Float
            if name.contains("Blink") {
                let step: Float = name.contains("Blink25") ? 1
                    : (name.contains("Blink50") ? 2
                    : (name.contains("Blink75") ? 3 : 4))
                weight = max(0, 1 - abs(blink * 4 - step))
            } else if name.contains("Happy") {
                weight = (isEatingRequested || isCloseUpRequested) ? 0.65 * (1 - blink) : 0
            } else if name.contains("Sad") {
                weight = isAwaitingCallFallRescue ? 0.8 * (1 - blink) : 0
            } else if name.contains("Wide") {
                weight = isFollowingSnack ? 0.45 * (1 - blink) : 0
            } else {
                weight = 0
            }
            morpher.setWeight(CGFloat(weight), forTargetAt: index)
        }
    }
    func prepareWalkAnimation(in model: SCNNode) {
        addWalkAction(
            to: model.childNode(withName: "Foot_L", recursively: true),
            phaseOffset: 0.1,
            amplitude: 1,
            key: "leftFoot"
        )
        addWalkAction(
            to: model.childNode(withName: "Foot_R", recursively: true),
            phaseOffset: 0.6,
            amplitude: 1,
            key: "rightFoot"
        )
        addWalkAction(
            to: model.childNode(withName: "Arm_L", recursively: true),
            phaseOffset: 0.6,
            amplitude: 0.38,
            key: "leftArm"
        )
        addWalkAction(
            to: model.childNode(withName: "Arm_R", recursively: true),
            phaseOffset: 0.1,
            amplitude: 0.38,
            key: "rightArm"
        )
        addEarAction(
            to: model.childNode(withName: "Ear_L", recursively: true),
            angle: 0.12,
            key: "leftEar"
        )
        addEarAction(
            to: model.childNode(withName: "Ear_R", recursively: true),
            angle: -0.12,
            key: "rightEar"
        )

        setWalking(false)
    }
    func addWalkAction(
        to node: SCNNode?,
        phaseOffset: Float,
        amplitude: Float,
        key: String
    ) {
        guard let node else { return }
        let restOrientation = node.simdOrientation
        walkRestOrientations[key] = restOrientation
        let cycleDuration: CGFloat = 1.6
        let cycle = SCNAction.customAction(duration: cycleDuration) { node, elapsed in
            let progress = Float(elapsed / cycleDuration) + phaseOffset
            let angle = arFootStepAngle(at: progress) * amplitude
            node.simdOrientation = restOrientation
                * simd_quatf(angle: angle, axis: SIMD3<Float>(1, 0, 0))
        }
        walkActions[key] = .repeatForever(cycle)
    }
    func addEarAction(
        to node: SCNNode?,
        angle: CGFloat,
        key: String
    ) {
        guard let node else { return }
        walkRestOrientations[key] = node.simdOrientation
        let outward = SCNAction.rotateBy(
            x: 0, y: isYangpakaModel ? 0 : angle,
            z: isYangpakaModel ? angle : 0, duration: 0.8
        )
        let inward = SCNAction.rotateBy(
            x: 0, y: isYangpakaModel ? 0 : -angle,
            z: isYangpakaModel ? -angle : 0, duration: 0.8
        )
        walkActions[key] = SCNAction.repeatForever(
            .sequence([outward, inward])
        )
    }
    func setWalking(_ isWalking: Bool) {
        guard let sheepContainer, let model = sheepContainer.childNodes.first else { return }
        let shouldAnimate = isWalking
            && isSpatiallyMoving
            && sheepContainer.action(forKey: "spatialMove") != nil
            && !isEatingRequested
        let nodes = [
            ("Foot_L", "leftFoot"),
            ("Foot_R", "rightFoot"),
            ("Arm_L", "leftArm"),
            ("Arm_R", "rightArm"),
            ("Ear_L", "leftEar"),
            ("Ear_R", "rightEar")
        ]

        for (name, key) in nodes {
            let node = model.childNode(withName: name, recursively: true)
            guard let action = walkActions[key] else { continue }
            if shouldAnimate {
                if node?.action(forKey: key) == nil {
                    node?.runAction(action, forKey: key)
                }
            } else {
                guard let node, node.action(forKey: key) != nil else { continue }
                node.removeAction(forKey: key)
                if let restOrientation = walkRestOrientations[key] {
                    node.simdOrientation = restOrientation
                }
            }
        }
    }
    func setEating(_ isEating: Bool) {
        guard
            appliedEating != isEating,
            let model = sheepContainer?.childNodes.first
        else { return }

        appliedEating = isEating
        model.removeAction(forKey: "eating")

        guard isEating else {
            if let modelBaseTransform {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.18
                model.transform = modelBaseTransform
                SCNTransaction.commit()
            }
            return
        }

        let bowDown = SCNAction.group([
            .moveBy(x: 0, y: -0.07, z: 0.04, duration: 0.28),
            .rotateBy(x: 0.24, y: 0, z: 0, duration: 0.28)
        ])
        let nibbleDown = SCNAction.moveBy(
            x: 0,
            y: -0.018,
            z: 0,
            duration: 0.16
        )
        nibbleDown.timingMode = .easeInEaseOut
        let nibbleUp = SCNAction.moveBy(
            x: 0,
            y: 0.018,
            z: 0,
            duration: 0.16
        )
        nibbleUp.timingMode = .easeInEaseOut
        let nibble = SCNAction.repeat(
            .sequence([nibbleDown, nibbleUp]),
            count: 3
        )
        let rise = SCNAction.group([
            .moveBy(x: 0, y: 0.07, z: -0.04, duration: 0.28),
            .rotateBy(x: -0.24, y: 0, z: 0, duration: 0.28)
        ])
        model.runAction(
            .sequence([bowDown, nibble, rise]),
            forKey: "eating"
        )
    }
}
