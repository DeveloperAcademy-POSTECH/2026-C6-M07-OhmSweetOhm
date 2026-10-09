import AVFoundation
import RealityKit
import SwiftUI

struct OSOSheepModelView: UIViewRepresentable {
    let isWalking: Bool
    let isSinging: Bool
    let singingAudioPlayer: AVAudioPlayer?
    let movementDirection: CGFloat
    let hurtReactionRequestID: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARView {
        let realityView = ARView(
            frame: .zero,
            cameraMode: .nonAR,
            automaticallyConfigureSession: false
        )
        realityView.isOpaque = false
        realityView.backgroundColor = .clear
        realityView.environment.background = .color(.clear)
        realityView.isUserInteractionEnabled = false
        context.coordinator.isWalkingRequested = isWalking
        context.coordinator.isSingingRequested = isSinging
        context.coordinator.singingAudioPlayer = singingAudioPlayer
        context.coordinator.movementDirection = Float(movementDirection)
        context.coordinator.lastHurtReactionRequestID = hurtReactionRequestID

        context.coordinator.loadTask = Task { @MainActor [weak realityView] in
            guard let realityView else { return }

            do {
                let sheep: Entity
                do {
                    sheep = try await Entity(named: "Yangpaka.usdz", in: .main)
                } catch {
                    sheep = try await Entity(named: "Sheep", in: .main)
                }
                guard !Task.isCancelled else { return }
                sheep.stopAllAnimations(recursive: true)
                context.coordinator.brightenWool(in: sheep)

                let bounds = sheep.visualBounds(relativeTo: nil)
                let largestExtent = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
                let scale = largestExtent > 0 ? 2 / largestExtent : 1

                sheep.scale = SIMD3(repeating: scale)
                sheep.position = -(bounds.center * scale) + SIMD3(0, 0, -2.4)
                context.coordinator.prepareWalkAnimation(for: sheep)

                let anchor = AnchorEntity(world: .zero)
                anchor.addChild(sheep)

                let keyLight = DirectionalLight()
                keyLight.light.intensity = 1_800
                keyLight.look(
                    at: SIMD3(0, 0, -2.4),
                    from: SIMD3(1, 2, 1),
                    relativeTo: nil
                )
                anchor.addChild(keyLight)

                realityView.scene.addAnchor(anchor)
            } catch {
                assertionFailure("Failed to load Yangpaka.usdz or Sheep.usdz: \(error)")
            }
        }

        return realityView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.setWalking(isWalking)
        context.coordinator.setSinging(isSinging)
        context.coordinator.singingAudioPlayer = singingAudioPlayer
        context.coordinator.setMovementDirection(Float(movementDirection))
        if context.coordinator.lastHurtReactionRequestID != hurtReactionRequestID {
            context.coordinator.lastHurtReactionRequestID = hurtReactionRequestID
            context.coordinator.triggerHurtReaction()
        }
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        coordinator.stopWalking(animated: false)
        uiView.scene.anchors.removeAll()
    }

    final class Coordinator: NSObject {
        var loadTask: Task<Void, Never>?
        var isWalkingRequested = false
        var isSingingRequested = false
        weak var singingAudioPlayer: AVAudioPlayer?
        private var singingEnergy: Float = 0
        var movementDirection: Float = 0
        var lastHurtReactionRequestID = 0
        private var hurtReactionStartedAt: CFTimeInterval = -.infinity

        private var displayLink: CADisplayLink?
        private var walkStartTime: CFTimeInterval = 0
        private var walkMotionStartedAt: CFTimeInterval = 0
        private var sheep: Entity?
        private var leftFoot: Entity?
        private var rightFoot: Entity?
        private var leftArm: Entity?
        private var rightArm: Entity?
        private var leftEar: Entity?
        private var rightEar: Entity?
        private var head: Entity?
        private var baseSheepTransform: Transform?
        private var baseLeftFootTransform: Transform?
        private var baseRightFootTransform: Transform?
        private var baseLeftArmTransform: Transform?
        private var baseRightArmTransform: Transform?
        private var baseLeftEarTransform: Transform?
        private var baseRightEarTransform: Transform?
        private var baseHeadTransform: Transform?
        private struct CharacterRig {
            let model: ModelEntity
            let rest: [Transform]
            let names: [String]
        }
        private var characterRigs: [CharacterRig] = []
        private var eyelidModels: [ModelEntity] = []

        func brightenWool(in entity: Entity) {
            if let model = entity as? ModelEntity, var component = model.model {
                component.materials = component.materials.map { material in
                    let name = (material.name ?? "")
                        .lowercased()
                        .replacingOccurrences(of: "_", with: " ")
                    guard name.contains("emitter wool")
                            || name.contains("soft cream wool")
                            || name.contains("boucle") else { return material }
                    let ivory = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1)
                    if var wool = material as? PhysicallyBasedMaterial {
                        wool.baseColor = .init(tint: ivory)
                        return wool
                    }
                    if var wool = material as? SimpleMaterial {
                        wool.color = .init(tint: ivory)
                        return wool
                    }
                    return material
                }
                model.model = component
            }
            for child in entity.children { brightenWool(in: child) }
        }

        private func collectCharacterRigs(in entity: Entity) {
            if let model = entity as? ModelEntity {
                if !model.jointNames.isEmpty {
                    let names = model.jointNames.map { name in
                        String(name.split(separator: "/").last ?? Substring(name))
                            .replacingOccurrences(of: ".", with: "_")
                    }
                    characterRigs.append(.init(model: model, rest: model.jointTransforms, names: names))
                }
                if let mesh = model.model?.mesh {
                    if model.components[BlendShapeWeightsComponent.self] == nil {
                        model.components.set(BlendShapeWeightsComponent(
                            weightsMapping: BlendShapeWeightsMapping(meshResource: mesh)
                        ))
                    }
                    if let blend = model.components[BlendShapeWeightsComponent.self],
                       blend.weightSet.contains(where: { weights in
                           weights.weightNames.contains(where: { $0.contains("Blink_L") })
                       }) {
                        eyelidModels.append(model)
                    }
                }
            }
            for child in entity.children { collectCharacterRigs(in: child) }
        }

        func prepareWalkAnimation(for sheep: Entity) {
            self.sheep = sheep
            collectCharacterRigs(in: sheep)
            if !characterRigs.isEmpty {
                baseSheepTransform = sheep.transform
                startAnimationLoop()
                return
            }
            leftFoot = sheep.findEntity(named: "Foot_L")
            rightFoot = sheep.findEntity(named: "Foot_R")
            leftArm = sheep.findEntity(named: "Arm_L")
            rightArm = sheep.findEntity(named: "Arm_R")
            leftEar = sheep.findEntity(named: "Ear_L")
            rightEar = sheep.findEntity(named: "Ear_R")
            head = sheep.findEntity(named: "Head")
                ?? sheep.findEntity(named: "Face")
            baseSheepTransform = sheep.transform
            baseLeftFootTransform = leftFoot?.transform
            baseRightFootTransform = rightFoot?.transform
            baseLeftArmTransform = leftArm?.transform
            baseRightArmTransform = rightArm?.transform
            baseLeftEarTransform = leftEar?.transform
            baseRightEarTransform = rightEar?.transform
            baseHeadTransform = head?.transform

            startAnimationLoop()
        }

        func setWalking(_ isWalking: Bool) {
            guard isWalkingRequested != isWalking else { return }
            isWalkingRequested = isWalking
            if isWalking {
                walkMotionStartedAt = CACurrentMediaTime()
                restore(head, to: baseHeadTransform, animated: true)
            }
        }

        func setMovementDirection(_ direction: Float) {
            movementDirection = direction
        }

        func setSinging(_ isSinging: Bool) {
            isSingingRequested = isSinging
        }

        func triggerHurtReaction() {
            hurtReactionStartedAt = CACurrentMediaTime()
        }

        private func startAnimationLoop() {
            guard sheep != nil, displayLink == nil else { return }

            walkStartTime = CACurrentMediaTime()
            walkMotionStartedAt = walkStartTime
            let displayLink = CADisplayLink(
                target: self,
                selector: #selector(updateWalkCycle(_:))
            )
            displayLink.add(to: .main, forMode: .common)
            displayLink.preferredFramesPerSecond = 30
            self.displayLink = displayLink
        }

        func stopWalking(animated: Bool) {
            displayLink?.invalidate()
            displayLink = nil

            restore(sheep, to: baseSheepTransform, animated: animated)
            restore(leftFoot, to: baseLeftFootTransform, animated: animated)
            restore(rightFoot, to: baseRightFootTransform, animated: animated)
            restore(leftArm, to: baseLeftArmTransform, animated: animated)
            restore(rightArm, to: baseRightArmTransform, animated: animated)
            restore(leftEar, to: baseLeftEarTransform, animated: animated)
            restore(rightEar, to: baseRightEarTransform, animated: animated)
        }

        @objc
        private func updateWalkCycle(_ displayLink: CADisplayLink) {
            guard
                let sheep,
                let baseSheepTransform
            else { return }

            let elapsedTime = Float(displayLink.timestamp - walkStartTime)
            if !characterRigs.isEmpty {
                updateYangpakaCycle(elapsedTime: elapsedTime)
                return
            }
            if isSingingRequested {
                updateSingingCycle(elapsedTime: elapsedTime)
                return
            }
            guard isWalkingRequested else {
                updateIdleCycle(elapsedTime: elapsedTime)
                return
            }
            let phase = elapsedTime * .pi * 3.6
            let step = sin(phase)
            let bounce = abs(step)
            let earFlutter = sin((phase * 1.6) + 0.4)

            var sheepTransform = baseSheepTransform
            sheepTransform.translation.y += bounce * 0.080
            sheepTransform.rotation = simd_quatf(
                angle: step * 0.040,
                axis: SIMD3(0, 0, 1)
            ) * simd_quatf(
                angle: movementDirection * 0.72,
                axis: SIMD3(0, 1, 0)
            ) * baseSheepTransform.rotation
            sheep.transform = sheepTransform

            applyFootStep(
                to: leftFoot,
                baseTransform: baseLeftFootTransform,
                amount: step
            )
            applyFootStep(
                to: rightFoot,
                baseTransform: baseRightFootTransform,
                amount: -step
            )
            applyArmSwing(
                to: leftArm,
                baseTransform: baseLeftArmTransform,
                amount: -step
            )
            applyArmSwing(
                to: rightArm,
                baseTransform: baseRightArmTransform,
                amount: step
            )
            applyEarFlutter(
                to: leftEar,
                baseTransform: baseLeftEarTransform,
                amount: earFlutter
            )
            applyEarFlutter(
                to: rightEar,
                baseTransform: baseRightEarTransform,
                amount: -earFlutter
            )
        }

        private func updateSingingEnergy() -> Float {
            let target: Float
            if isSingingRequested,
               let singingAudioPlayer,
               singingAudioPlayer.isPlaying {
                singingAudioPlayer.updateMeters()
                let decibels = singingAudioPlayer.averagePower(forChannel: 0)
                target = min(1, max(0, (decibels + 30) / 18))
            } else {
                target = 0
            }
            let response: Float = target > singingEnergy ? 0.45 : 0.24
            singingEnergy += (target - singingEnergy) * response
            return singingEnergy
        }

        private func footStepAngle(at progress: Float) -> Float {
            let phase = progress - floor(progress)
            func eased(_ value: Float) -> Float {
                let t = min(1, max(0, value))
                return t * t * (3 - 2 * t)
            }

            if phase < 0.30 {
                // Lift and reach forward, rather than vibrating around the rest pose.
                return -0.32 + 1.10 * eased(phase / 0.30)
            }
            if phase < 0.46 {
                // Lower the foot onto the floor.
                return 0.78 - 0.60 * eased((phase - 0.30) / 0.16)
            }
            if phase < 0.82 {
                // Keep it planted while the body passes over it.
                return 0.18 - 0.50 * eased((phase - 0.46) / 0.36)
            }
            return -0.32
        }

        private func updateYangpakaCycle(elapsedTime: Float) {
            guard let sheep, let baseSheepTransform else { return }
            var body = baseSheepTransform
            let voice = updateSingingEnergy()
            let hurtElapsed = Float(CACurrentMediaTime() - hurtReactionStartedAt)
            let recoil = hurtElapsed >= 0 && hurtElapsed < 1.5
                ? min(1, hurtElapsed / 0.12) * max(0, 1 - max(0, hurtElapsed - 0.28) / 1.22)
                : 0
            let walking = isWalkingRequested && !isSingingRequested && recoil == 0
            let walkElapsed = max(0, Float(CACurrentMediaTime() - walkMotionStartedAt))
            let walkProgress = (walkElapsed / 1.6).truncatingRemainder(dividingBy: 1)
            let walkBlend = walking ? min(1, walkElapsed / 0.28) : 0
            let leftStep = footStepAngle(at: walkProgress) * walkBlend
            let rightStep = footStepAngle(at: walkProgress + 0.5) * walkBlend
            let weightShift = sin(walkProgress * 2 * .pi) * walkBlend
            let idlePhase = elapsedTime * 3.2
            body.translation.y += isSingingRequested
                ? voice * 0.035 + abs(sin(elapsedTime * 1.7)) * 0.012
                : (walking ? (1 - cos(walkProgress * 2 * .pi)) * 0.0015 * walkBlend
                   : sin(elapsedTime * 2) * 0.012)
            if walking {
                body.translation.x -= weightShift * 0.018
            }
            body.translation.z -= recoil * 0.065
            let singingSway = isSingingRequested ? sin(elapsedTime * 1.55) * 0.10 : 0
            let singingLean = isSingingRequested ? voice * -0.055 : 0
            body.rotation = simd_quatf(angle: recoil * -0.09 + singingLean, axis: [1, 0, 0])
                * simd_quatf(angle: movementDirection * 0.72 + singingSway, axis: [0, 1, 0])
                * simd_quatf(angle: walking ? weightShift * 0.035 : 0, axis: [0, 0, 1])
                * baseSheepTransform.rotation
            sheep.transform = body
            updateYangpakaEyes(elapsedTime: elapsedTime, recoil: recoil, voice: voice)

            for rig in characterRigs where rig.rest.count == rig.names.count {
                var pose = rig.rest
                for index in pose.indices {
                    let name = rig.names[index]
                    let rotation: simd_quatf
                    switch name {
                    case "foot_L", "foot_R":
                        let side: Float = name == "foot_L" ? 1 : -1
                        let step = side > 0 ? leftStep : rightStep
                        rotation = simd_quatf(angle: recoil > 0 ? recoil * side * 0.22 : (walking ? step : 0), axis: [1, 0, 0])
                    case "arm_R", "arm_L":
                        let side: Float = name == "arm_R" ? 1 : -1
                        let singingGesture = side * (0.30 + voice * 0.24)
                            + sin(elapsedTime * 2.8 + (side > 0 ? 0 : 0.7)) * 0.10
                        let counterStep = side > 0 ? leftStep : rightStep
                        rotation = simd_quatf(angle: recoil > 0 ? recoil * side * 0.22 : (walking ? counterStep * 0.38 : (isSingingRequested ? singingGesture : 0)), axis: [1, 0, 0])
                    case "ear_L":
                        let flutter = walking ? weightShift * 0.12 : sin(idlePhase * 1.6) * 0.14
                        rotation = simd_quatf(angle: recoil * 0.85 + (flutter + (isSingingRequested ? voice * 0.22 : 0)) * (1 - recoil), axis: [0, 0, 1])
                    case "ear_R":
                        let flutter = walking ? weightShift * 0.12 : sin(idlePhase * 1.6 + 0.4) * 0.14
                        rotation = simd_quatf(angle: -recoil * 0.85 - (flutter + (isSingingRequested ? voice * 0.22 : 0)) * (1 - recoil), axis: [0, 0, 1])
                    case "head":
                        let pitch = isSingingRequested
                            ? -0.04 - voice * 0.20 + sin(elapsedTime * 2.2) * 0.035
                            : sin(elapsedTime * 0.72) * 0.08
                        rotation = simd_quatf(angle: -recoil * 0.28 + pitch * (1 - recoil), axis: [1, 0, 0])
                            * simd_quatf(angle: isSingingRequested ? sin(elapsedTime * 1.25) * 0.065 : 0, axis: [0, 0, 1])
                    default:
                        rotation = simd_quatf(angle: 0, axis: [0, 0, 1])
                    }
                    pose[index].rotation = rig.rest[index].rotation * rotation
                }
                rig.model.jointTransforms = pose
            }
        }

        private func updateYangpakaEyes(elapsedTime: Float, recoil: Float, voice: Float) {
            let blinkPhase = (elapsedTime + 2).truncatingRemainder(dividingBy: 3.8)
            let blink: Float
            if blinkPhase < 0.10 {
                blink = blinkPhase / 0.10
            } else if blinkPhase < 0.24 {
                blink = 1
            } else if blinkPhase < 0.40 {
                blink = 1 - (blinkPhase - 0.24) / 0.16
            } else {
                blink = 0
            }
            for eyelids in eyelidModels {
                guard var component = eyelids.components[BlendShapeWeightsComponent.self] else { continue }
                for group in component.weightSet.indices {
                    var weights = component.weightSet[group]
                    for index in weights.weightNames.indices {
                        let name = weights.weightNames[index]
                        if name.contains("Blink") {
                            let step: Float = name.contains("Blink25") ? 1
                                : (name.contains("Blink50") ? 2
                                : (name.contains("Blink75") ? 3 : 4))
                            weights.weights[index] = max(0, 1 - abs(blink * 4 - step))
                        } else if name.contains("Happy") {
                            weights.weights[index] = isSingingRequested
                                ? (0.35 + voice * 0.45) * (1 - blink) * (1 - recoil) : 0
                        } else if name.contains("Sad") {
                            weights.weights[index] = recoil * 0.9 * (1 - blink)
                        }
                    }
                    component.weightSet[group] = weights
                }
                eyelids.components.set(component)
            }
        }

        private func updateIdleCycle(elapsedTime: Float) {
            guard let sheep, var sheepTransform = baseSheepTransform else { return }

            let breath = (sin(elapsedTime * 2.0) + 1) * 0.5
            sheepTransform.translation.y += breath * 0.018
            sheepTransform.rotation = simd_quatf(
                angle: sin(elapsedTime * 0.48) * 0.045,
                axis: SIMD3(0, 1, 0)
            ) * sheepTransform.rotation
            sheep.transform = sheepTransform

            if let head, var headTransform = baseHeadTransform {
                headTransform.rotation = simd_quatf(
                    angle: sin(elapsedTime * 0.72) * 0.24,
                    axis: SIMD3(0, 1, 0)
                ) * headTransform.rotation
                head.transform = headTransform
            }

            applyEarFlutter(
                to: leftEar,
                baseTransform: baseLeftEarTransform,
                amount: sin(elapsedTime * 1.35) * 0.36
            )
            applyEarFlutter(
                to: rightEar,
                baseTransform: baseRightEarTransform,
                amount: -sin((elapsedTime * 1.35) + 0.5) * 0.36
            )

            restore(leftFoot, to: baseLeftFootTransform, animated: false)
            restore(rightFoot, to: baseRightFootTransform, animated: false)
            restore(leftArm, to: baseLeftArmTransform, animated: false)
            restore(rightArm, to: baseRightArmTransform, animated: false)
        }

        private func applyFootStep(
            to foot: Entity?,
            baseTransform: Transform?,
            amount: Float
        ) {
            guard let foot, var transform = baseTransform else { return }

            transform.translation.y += amount * 0.14
            transform.translation.z += max(amount, 0) * 0.25
            foot.transform = transform
        }

        private func applyArmSwing(
            to arm: Entity?,
            baseTransform: Transform?,
            amount: Float
        ) {
            guard let arm, var transform = baseTransform else { return }

            transform.rotation = simd_quatf(
                angle: amount * 0.26,
                axis: SIMD3(1, 0, 0)
            ) * transform.rotation
            arm.transform = transform
        }

        private func applyEarFlutter(
            to ear: Entity?,
            baseTransform: Transform?,
            amount: Float
        ) {
            guard let ear, var transform = baseTransform else { return }

            transform.rotation = simd_quatf(
                angle: amount * 0.32,
                axis: SIMD3(0, 1, 0)
            ) * transform.rotation
            ear.transform = transform
        }

        private func restore(
            _ entity: Entity?,
            to transform: Transform?,
            animated: Bool
        ) {
            guard let entity, let transform else { return }

            if animated {
                _ = entity.move(
                    to: transform,
                    relativeTo: entity.parent,
                    duration: 0.16,
                    timingFunction: .easeInOut
                )
            } else {
                entity.transform = transform
            }
        }

        private func updateSingingCycle(elapsedTime: Float) {
            guard let sheep, var sheepTransform = baseSheepTransform else { return }

            let voice = updateSingingEnergy()
            let beat = sin(elapsedTime * .pi * 3.2)
            let halfBeat = sin(elapsedTime * .pi * 1.6)
            sheepTransform.translation.y += voice * 0.045 + abs(halfBeat) * 0.012
            sheepTransform.rotation = simd_quatf(
                angle: halfBeat * 0.09,
                axis: SIMD3(0, 0, 1)
            ) * baseSheepTransform!.rotation
            sheep.transform = sheepTransform

            if let head, var transform = baseHeadTransform {
                transform.rotation = simd_quatf(
                    angle: beat * 0.04 - voice * 0.19,
                    axis: SIMD3(1, 0, 0)
                ) * simd_quatf(
                    angle: halfBeat * 0.10,
                    axis: SIMD3(0, 1, 0)
                ) * transform.rotation
                head.transform = transform
            }

            applyArmSwing(
                to: leftArm,
                baseTransform: baseLeftArmTransform,
                amount: 0.30 + voice * 0.28 + (beat * 0.08)
            )
            applyArmSwing(
                to: rightArm,
                baseTransform: baseRightArmTransform,
                amount: -0.30 - voice * 0.28 - (beat * 0.08)
            )
            applyEarFlutter(
                to: leftEar,
                baseTransform: baseLeftEarTransform,
                amount: beat * 0.14 + voice * 0.24
            )
            applyEarFlutter(
                to: rightEar,
                baseTransform: baseRightEarTransform,
                amount: -beat * 0.14 - voice * 0.24
            )
        }
    }
}
