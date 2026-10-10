import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    func presentDiscovery(_ material: OSOWalkMaterial) {
        discoveryTask?.cancel()
        stopRoaming()
        showHeldMaterial(material)

        guard
            let frame = sceneView?.session.currentFrame,
            let planeIdentifier = placementPlaneIdentifier,
            let plane = frame.anchors.first(where: {
                $0.identifier == planeIdentifier
            }) as? ARPlaneAnchor,
            let target = targetOnPlane(
                plane,
                cameraTransform: frame.camera.transform
            )
        else { return }

        isRoamingWalking = true
        setWalking(true)
        walkSheep(to: target, duration: 1.35)

        discoveryTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(1.35))
            guard !Task.isCancelled else { return }

            isRoamingWalking = false
            setWalking(isWalkingRequested)
            playFoundCelebration()

            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            heldMaterialNode?.removeFromParentNode()
            heldMaterialNode = nil
            discoveryTask = nil

            if isWalkModeActiveRequested {
                scheduleRoamingIfNeeded()
            }
        }
    }
    func presentWalkSnackFeeding() {
        discoveryTask?.cancel()
        discoveryTask = nil
        heldMaterialNode?.removeFromParentNode()
        heldMaterialNode = nil
        walkFeedingTask?.cancel()
        stopRoaming()
        resetSearchBody()

        guard
            let frame = sceneView?.session.currentFrame,
            let planeIdentifier = placementPlaneIdentifier,
            let plane = frame.anchors.first(where: {
                $0.identifier == planeIdentifier
            }) as? ARPlaneAnchor,
            let target = targetOnPlane(
                plane,
                cameraTransform: frame.camera.transform
            )
        else { return }

        isRoamingWalking = true
        setWalking(true)
        walkSheep(to: target, duration: 1.8)

        walkFeedingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }

            isRoamingWalking = false
            setWalking(isWalkingRequested)
            playWalkSnackEating()

            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            playSnackHappiness()

            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            resetSearchBody()
            walkFeedingTask = nil

            if isWalkModeActiveRequested {
                scheduleRoamingIfNeeded()
            }
        }
    }
    func stopWalkFeeding() {
        walkFeedingTask?.cancel()
        walkFeedingTask = nil
        isRoamingWalking = false
        resetSearchBody()
        setWalking(isWalkingRequested)

        if isPlaced,
           !isCloseUpRequested,
           !isEatingRequested,
           isVisibleRequested {
            scheduleRoamingIfNeeded()
        }
    }
    func playWalkSnackEating() {
        guard let body = sheepContainer?.childNodes.first else { return }
        resetSearchBody()

        let bowDown = SCNAction.group([
            .moveBy(x: 0, y: -0.07, z: 0.04, duration: 0.28),
            .rotateBy(x: 0.24, y: 0, z: 0, duration: 0.28)
        ])
        let nibble = SCNAction.repeat(
            .sequence([
                .moveBy(x: 0, y: -0.025, z: 0, duration: 0.11),
                .moveBy(x: 0, y: 0.025, z: 0, duration: 0.11)
            ]),
            count: 4
        )
        let rise = SCNAction.group([
            .moveBy(x: 0, y: 0.07, z: -0.04, duration: 0.28),
            .rotateBy(x: -0.24, y: 0, z: 0, duration: 0.28)
        ])
        body.runAction(
            .sequence([bowDown, nibble, rise]),
            forKey: "walkSnackEating"
        )
    }
    func playSnackHappiness() {
        if playSnackLoveIfSelected() { return }
        guard
            let sheepContainer,
            let model = sheepContainer.childNodes.first
        else { return }

        let hopUp = SCNAction.moveBy(
            x: 0,
            y: 0.04,
            z: 0,
            duration: 0.12
        )
        hopUp.timingMode = .easeOut
        let hopDown = SCNAction.moveBy(
            x: 0,
            y: -0.04,
            z: 0,
            duration: 0.12
        )
        hopDown.timingMode = .easeIn
        sheepContainer.runAction(
            .repeat(.sequence([hopUp, hopDown]), count: 2),
            forKey: "snackHappiness"
        )

        let ears: [(String, CGFloat)] = [
            ("Ear_L", 1),
            ("Ear_R", -1)
        ]
        for (name, direction) in ears {
            guard let ear = model.childNode(withName: name, recursively: true) else {
                continue
            }
            let flapOut = SCNAction.rotateBy(
                x: 0,
                y: 0,
                z: 0.34 * direction,
                duration: 0.10
            )
            let flapIn = SCNAction.rotateBy(
                x: 0,
                y: 0,
                z: -0.34 * direction,
                duration: 0.10
            )
            ear.runAction(
                .repeat(.sequence([flapOut, flapIn]), count: 4),
                forKey: "snackHappyEar"
            )
        }
    }
    func stopDiscoveryPresentation() {
        discoveryTask?.cancel()
        discoveryTask = nil
        heldMaterialNode?.removeFromParentNode()
        heldMaterialNode = nil
        isRoamingWalking = false
        setWalking(isWalkingRequested)

        if isPlaced,
           !isCloseUpRequested,
           !isEatingRequested,
           isVisibleRequested {
            scheduleRoamingIfNeeded()
        }
    }
    func showHeldMaterial(_ material: OSOWalkMaterial) {
        heldMaterialNode?.removeFromParentNode()
        guard
            let sheepContainer,
            let image = UIImage(named: materialARAssetName(material))
        else { return }

        let model = sheepContainer.childNodes.first
        let rightArm = model?.childNode(
            withName: "Arm_R",
            recursively: true
        )
        let modelScale = max(model?.scale.x ?? 1, 0.0001)
        let materialSize: CGFloat = rightArm == nil
            ? 0.14
            : CGFloat(0.14 / modelScale)
        let geometry = SCNPlane(
            width: materialSize,
            height: materialSize
        )
        let sceneMaterial = SCNMaterial()
        sceneMaterial.diffuse.contents = image
        sceneMaterial.lightingModel = .constant
        sceneMaterial.isDoubleSided = true
        sceneMaterial.writesToDepthBuffer = false
        geometry.materials = [sceneMaterial]

        let node = SCNNode(geometry: geometry)
        node.name = "HeldWalkMaterial"
        if let rightArm {
            let bounds = rightArm.boundingBox
            node.position = SCNVector3(
                (bounds.min.x + bounds.max.x) * 0.5,
                bounds.min.y,
                bounds.max.z + (0.02 / modelScale)
            )
            rightArm.addChildNode(node)
        } else {
            node.position = SCNVector3(0.13, 0.25, 0.09)
            sheepContainer.addChildNode(node)
        }
        node.renderingOrder = 20
        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .Y
        node.constraints = [billboard]
        node.scale = SCNVector3(0.01, 0.01, 0.01)
        heldMaterialNode = node

        let pop = SCNAction.scale(to: 1, duration: 0.22)
        pop.timingMode = .easeOut
        node.runAction(pop, forKey: "materialPop")
    }
    func materialARAssetName(_ material: OSOWalkMaterial) -> String {
        switch material {
        case .sand: "sand"
        case .stone: "rock"
        case .water: "water"
        case .branch: "branch"
        }
    }
    func playSearchingMotion() {
        guard let body = sheepContainer?.childNodes.first else { return }
        resetSearchBody()
        onSearchingMotionChanged?(true)

        let lowerBody = SCNAction.group([
            .rotateBy(x: 0.16, y: 0, z: 0, duration: 0.35),
            .moveBy(x: 0, y: -0.025, z: 0.035, duration: 0.35)
        ])
        let searchLeft = SCNAction.group([
            .rotateBy(x: 0, y: 0.16, z: 0.10, duration: 0.42),
            .moveBy(x: -0.018, y: 0, z: 0.012, duration: 0.42)
        ])
        let searchRight = SCNAction.group([
            .rotateBy(x: 0, y: -0.32, z: -0.20, duration: 0.68),
            .moveBy(x: 0.036, y: 0, z: -0.018, duration: 0.68)
        ])
        let returnToCenter = SCNAction.group([
            .rotateBy(x: 0, y: 0.16, z: 0.10, duration: 0.42),
            .moveBy(x: -0.018, y: 0, z: 0.006, duration: 0.42)
        ])
        let raiseBody = SCNAction.group([
            .rotateBy(x: -0.16, y: 0, z: 0, duration: 0.35),
            .moveBy(x: 0, y: 0.025, z: -0.035, duration: 0.35)
        ])
        body.runAction(
            .sequence([
                lowerBody,
                .wait(duration: 0.18),
                searchLeft,
                searchRight,
                returnToCenter,
                .wait(duration: 0.18),
                raiseBody
            ]),
            forKey: "searchingBody"
        )
    }
    func playFoundCelebration() {
        guard let sheepContainer else { return }

        let hopUp = SCNAction.moveBy(
            x: 0,
            y: 0.035,
            z: 0,
            duration: 0.12
        )
        hopUp.timingMode = .easeOut
        let hopDown = SCNAction.moveBy(
            x: 0,
            y: -0.035,
            z: 0,
            duration: 0.12
        )
        hopDown.timingMode = .easeIn
        sheepContainer.runAction(
            .repeat(.sequence([hopUp, hopDown]), count: 2),
            forKey: "foundCelebration"
        )
        heldMaterialNode?.runAction(
            .repeat(
                .sequence([
                    .scale(to: 1.12, duration: 0.14),
                    .scale(to: 1, duration: 0.14)
                ]),
                count: 3
            ),
            forKey: "materialCelebrate"
        )
    }
    func resetSearchBody() {
        guard let body = sheepContainer?.childNodes.first else { return }
        body.removeAction(forKey: "searchingBody")
        body.removeAction(forKey: "walkSnackEating")
        if let modelBaseTransform {
            body.transform = modelBaseTransform
        }
    }
}
