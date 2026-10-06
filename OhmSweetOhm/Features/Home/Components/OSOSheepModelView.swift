import RealityKit
import SwiftUI

struct OSOSheepModelView: UIViewRepresentable {
    let isWalking: Bool
    let isSinging: Bool
    let movementDirection: CGFloat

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

        context.coordinator.loadTask = Task { @MainActor [weak realityView] in
            guard let realityView else { return }

            do {
                let sheep = try await Entity(named: "Sheep", in: .main)
                guard !Task.isCancelled else { return }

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
                assertionFailure("Failed to load Sheep.usdz: \(error)")
            }
        }

        return realityView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.setWalking(isWalking)
        context.coordinator.setSinging(isSinging)
        context.coordinator.setMovementDirection(Float(movementDirection))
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

        func prepareWalkAnimation(for sheep: Entity) {
            self.sheep = sheep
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

        private func startAnimationLoop() {
            guard sheep != nil, displayLink == nil else { return }

            walkStartTime = CACurrentMediaTime()
            let displayLink = CADisplayLink(
                target: self,
                selector: #selector(updateWalkCycle(_:))
            )
            displayLink.add(to: .main, forMode: .common)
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
