import RealityKit
import SwiftUI

struct OSOSheepModelView: UIViewRepresentable {
    let isWalking: Bool
    let isSinging: Bool
    let movementDirection: CGFloat
    let hurtReactionRequestID: Int
    var neckStretch: Float = 0
    var isWatering = false
    var isEating = false
    var emotion: OSOEmotion = .idle
    var animates = true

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
        context.coordinator.movementDirection = Float(movementDirection)
        context.coordinator.lastHurtReactionRequestID = hurtReactionRequestID
        context.coordinator.neckStretch = neckStretch
        context.coordinator.isWatering = isWatering
        context.coordinator.isEating = isEating
        context.coordinator.emotion = emotion
        context.coordinator.animates = animates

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
                let scale = largestExtent > 0 ? 2.8 / largestExtent : 1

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
        context.coordinator.setMovementDirection(Float(movementDirection))
        context.coordinator.neckStretch = neckStretch
        context.coordinator.isWatering = isWatering
        context.coordinator.isEating = isEating
        context.coordinator.emotion = emotion
        context.coordinator.setAnimating(animates)
        if !animates { context.coordinator.applyStaticPose() }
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
        var movementDirection: Float = 0
        var lastHurtReactionRequestID = 0
        var neckStretch: Float = 0
        var isWatering = false
        var onPoseUpdated: ((Float) -> Void)?
        var isEating = false
        var emotion: OSOEmotion = .idle
        private var happiness: Float = 0
        private var sadness: Float = 0
        private var alertness: Float = 0
        private var tension: Float = 0
        private var eyeClosure: Float = 0
        var animates = true
        private var hurtReactionStartedAt: CFTimeInterval = -.infinity

        private var displayLink: CADisplayLink?
        private var walkStartTime: CFTimeInterval = 0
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

        /// Accumulate the animated joint chain, including the imported rig's axis/scale transforms.
        func jointPosition(named name: String, offset: SIMD3<Float>, relativeTo reference: Entity) -> SIMD3<Float>? {
            for rig in characterRigs {
                guard let index = rig.names.firstIndex(of: name) else { continue }
                let names = rig.model.jointNames
                let pose = rig.model.jointTransforms
                var chain = [index]
                var path = names[index]
                while let slash = path.lastIndex(of: "/") {
                    path = String(path[..<slash])
                    guard let parent = names.firstIndex(of: path) else { break }
                    chain.append(parent)
                }
                var matrix = rig.model.transformMatrix(relativeTo: reference)
                for joint in chain.reversed() { matrix *= pose[joint].matrix }
                let point = matrix * SIMD4(offset.x, offset.y, offset.z, 1)
                return SIMD3(point.x, point.y, point.z)
            }
            return nil
        }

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
                if !animates { applyStaticPose() }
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

        func applyStaticPose() {
            updateYangpakaCycle(elapsedTime: 0)
        }

        private func startAnimationLoop() {
            guard animates, sheep != nil, displayLink == nil else { return }

            walkStartTime = CACurrentMediaTime()
            let displayLink = CADisplayLink(
                target: self,
                selector: #selector(updateWalkCycle(_:))
            )
            displayLink.add(to: .main, forMode: .common)
            displayLink.preferredFramesPerSecond = 30
            self.displayLink = displayLink
        }

        func setAnimating(_ enabled: Bool) {
            guard animates != enabled else { return }
            animates = enabled
            if enabled { startAnimationLoop() }
            else { stopWalking(animated: false) }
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

        private func updateYangpakaCycle(elapsedTime: Float) {
            guard let sheep, let baseSheepTransform else { return }
            var body = baseSheepTransform
            let hurtElapsed = Float(CACurrentMediaTime() - hurtReactionStartedAt)
            let recoil = hurtElapsed >= 0 && hurtElapsed < 1.5
                ? min(1, hurtElapsed / 0.12) * max(0, 1 - max(0, hurtElapsed - 0.28) / 1.22)
                : 0
            let targetHappy: Float = isSingingRequested || isEating || emotion == .happy || emotion == .greeting || emotion == .closedUp ? 1 : emotion == .expectation ? 0.35 : 0
            let targetSad: Float = emotion == .disappointed ? 1 : 0
            let targetAlert: Float = emotion == .surprised || emotion == .expectation || emotion == .questioned ? 1 : 0
            let targetTension: Float = emotion == .angry ? 1 : 0
            let targetClosure: Float = emotion.isClosedExpression ? 1 : emotion == .dizzy ? 0.55 : 0
            // Ease expressions into the existing rig, preserving normal blinking.
            let smoothing: Float = animates ? 0.12 : 1
            happiness += (targetHappy - happiness) * smoothing
            sadness += (targetSad - sadness) * smoothing
            alertness += (targetAlert - alertness) * smoothing
            tension += (targetTension - tension) * smoothing
            eyeClosure += (targetClosure - eyeClosure) * (animates ? 0.18 : 1)
            let walking = isWalkingRequested && !isWatering && !isEating && !isSingingRequested && recoil == 0
            let phase = elapsedTime * (walking ? 8 : 3.2)
            let beat = sin(phase)
            body.translation.y += isSingingRequested
                ? abs(beat) * 0.05 : (walking ? abs(beat) * 0.035 : sin(elapsedTime * 2) * 0.012)
            body.translation.z -= recoil * 0.065
            body.translation.y += isEating ? abs(sin(elapsedTime * 11)) * 0.025 : 0
            body.rotation = simd_quatf(angle: recoil * -0.09, axis: [1, 0, 0]) * simd_quatf(
                angle: movementDirection * 0.72 + (isSingingRequested ? sin(phase * 0.5) * 0.1 : 0),
                axis: SIMD3(0, 1, 0)
            ) * baseSheepTransform.rotation
            if emotion == .dizzy {
                body.rotation = simd_quatf(angle: sin(elapsedTime * 3) * 0.16, axis: [0, 0, 1]) * body.rotation
            }
            sheep.transform = body
            updateYangpakaEyes(elapsedTime: elapsedTime, recoil: recoil)

            for rig in characterRigs where rig.rest.count == rig.names.count {
                var pose = rig.rest
                for index in pose.indices {
                    let name = rig.names[index]
                    let rotation: simd_quatf
                    switch name {
                    case "foot_L":
                        rotation = simd_quatf(angle: recoil > 0 ? recoil * 0.22 : (walking ? beat * 0.4 : (isSingingRequested ? 0.45 + beat * 0.16 : 0)), axis: [1, 0, 0])
                    case "foot_R":
                        rotation = simd_quatf(angle: recoil > 0 ? -recoil * 0.22 : (walking ? -beat * 0.4 : (isSingingRequested ? -0.45 - beat * 0.16 : 0)), axis: [1, 0, 0])
                    case "arm_R", "arm_L":
                        let side: Float = name == "arm_R" ? 1 : -1
                        let lift = isEating ? 0.65 + sin(elapsedTime * 11) * 0.12 : happiness * 0.42 + tension * 0.55 + alertness * 0.18
                        rotation = simd_quatf(angle: side * (walking ? beat * 0.4 : lift + happiness * beat * 0.08), axis: [1, 0, 0])
                    case "ear_L":
                        rotation = simd_quatf(angle: recoil * 0.85 + sadness * 0.65 - alertness * 0.22 + tension * 0.42 + sin(phase * 1.6) * (0.08 + happiness * 0.28) * (1 - recoil), axis: [0, 0, 1])
                    case "ear_R":
                        rotation = simd_quatf(angle: -recoil * 0.85 - sadness * 0.65 + alertness * 0.22 - tension * 0.42 - sin(phase * 1.6 + 0.4) * (0.08 + happiness * 0.28) * (1 - recoil), axis: [0, 0, 1])
                    case "head":
                        pose[index].translation.y += neckStretch * 0.18
                        if isEating {
                            pose[index].translation.y -= 0.12 + abs(sin(elapsedTime * 11)) * 0.025
                            pose[index].scale.y *= 0.97 + sin(elapsedTime * 11) * 0.025
                        }
                        rotation = simd_quatf(angle: -recoil * 0.28 + (isEating ? 0.60 + sin(elapsedTime * 11) * 0.12 : isWatering ? 0.22 : happiness > 0.5 ? beat * 0.13 : sadness * 0.16 + sin(elapsedTime * 0.72) * 0.08) * (1 - recoil), axis: [1, 0, 0])
                    default:
                        rotation = simd_quatf(angle: 0, axis: [0, 0, 1])
                    }
                    if name == "head", emotion == .questioned {
                        pose[index].rotation = rig.rest[index].rotation * rotation * simd_quatf(angle: 0.18, axis: [0, 0, 1])
                        continue
                    }
                    if name.lowercased().contains("neck") {
                        pose[index].scale.y *= 1 + neckStretch * 0.6
                    }
                    if isWatering, name == "arm_R" {
                        pose[index].rotation = rig.rest[index].rotation * simd_quatf(angle: 0.95 + sin(elapsedTime * 2.2) * 0.10, axis: [1, 0, 0])
                        continue
                    }
                    pose[index].rotation = rig.rest[index].rotation * rotation
                }
                rig.model.jointTransforms = pose
            }
            onPoseUpdated?(elapsedTime)
        }

        private func updateYangpakaEyes(elapsedTime: Float, recoil: Float) {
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
                            weights.weights[index] = max(0, 1 - abs(max(blink, eyeClosure) * 4 - step))
                        } else if name.contains("Happy") {
                            weights.weights[index] = happiness * 0.75 * (1 - max(blink, eyeClosure)) * (1 - recoil)
                        } else if name.contains("Wide") {
                            weights.weights[index] = alertness * 0.85 * (1 - max(blink, eyeClosure))
                        } else if name.contains("Angry") {
                            weights.weights[index] = tension * 0.9 * (1 - max(blink, eyeClosure))
                        } else if name.contains("Sulky") {
                            weights.weights[index] = sadness * 0.25 * (1 - max(blink, eyeClosure))
                        } else if name.contains("Sad") {
                            weights.weights[index] = max(recoil * 0.9, sadness * 0.85) * (1 - max(blink, eyeClosure))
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
                headTransform.translation.y += neckStretch * 0.18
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

            let beat = sin(elapsedTime * .pi * 3.2)
            let halfBeat = sin(elapsedTime * .pi * 1.6)
            sheepTransform.translation.y += (abs(beat) * 0.055) + 0.012
            sheepTransform.rotation = simd_quatf(
                angle: halfBeat * 0.12,
                axis: SIMD3(0, 0, 1)
            ) * baseSheepTransform!.rotation
            sheep.transform = sheepTransform

            if let head, var transform = baseHeadTransform {
                transform.rotation = simd_quatf(
                    angle: beat * 0.16,
                    axis: SIMD3(1, 0, 0)
                ) * simd_quatf(
                    angle: halfBeat * 0.18,
                    axis: SIMD3(0, 1, 0)
                ) * transform.rotation
                head.transform = transform
            }

            applyArmSwing(
                to: leftArm,
                baseTransform: baseLeftArmTransform,
                amount: 0.65 + (beat * 0.28)
            )
            applyArmSwing(
                to: rightArm,
                baseTransform: baseRightArmTransform,
                amount: -0.65 - (beat * 0.28)
            )
            applyEarFlutter(
                to: leftEar,
                baseTransform: baseLeftEarTransform,
                amount: beat * 0.72
            )
            applyEarFlutter(
                to: rightEar,
                baseTransform: baseRightEarTransform,
                amount: -beat * 0.72
            )
        }
    }
}
