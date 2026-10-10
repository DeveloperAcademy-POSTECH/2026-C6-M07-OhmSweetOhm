import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    @objc
    func handleRescuePan(_ recognizer: UIPanGestureRecognizer) {
        guard isAwaitingCallFallRescue,
              let sceneView else { return }

        let location = recognizer.location(in: sceneView)
        switch recognizer.state {
        case .began:
            rescueTouchStartPoint = location
            beginCallFallRescueGesture()
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .changed:
            guard let startPoint = rescueTouchStartPoint else { return }
            advanceCallFallRescue(
                upwardTravel: startPoint.y - location.y,
                requiredTravel: 90
            )
        case .ended, .cancelled, .failed:
            guard rescueTouchStartPoint != nil else { return }
            rescueTouchStartPoint = nil
            if isAwaitingCallFallRescue {
                cancelCallFallRescueGesture()
            }
        default:
            break
        }
    }

    func handlePettingHand(at normalizedPoint: CGPoint) {
        guard
            Date() >= pettingCooldownUntil,
            let sceneView,
            let facePoint = lastReportedFaceScreenPoint
        else {
            resetPettingTracking()
            return
        }

        let handPoint = CGPoint(
            x: normalizedPoint.x * sceneView.bounds.width,
            y: (1 - normalizedPoint.y) * sceneView.bounds.height
        )
        guard hypot(
            handPoint.x - facePoint.x,
            handPoint.y - facePoint.y
        ) <= 165 else {
            resetPettingTracking()
            return
        }

        pettingNearbyFrameCount += 1
        if let previous = lastPettingHandPoint {
            let deltaX = handPoint.x - previous.x
            let deltaY = handPoint.y - previous.y
            let movement = hypot(deltaX, deltaY)
            if movement < 95 {
                pettingTravel += movement
            }
        }
        lastPettingHandPoint = handPoint

        guard pettingNearbyFrameCount >= 3,
              pettingTravel >= 50 else { return }

        pettingCooldownUntil = Date().addingTimeInterval(4.5)
        resetPettingTracking()
        playPettingHappiness()
        onPettingDetected?()
    }

    func resetPettingTracking() {
        lastPettingHandPoint = nil
        pettingTravel = 0
        pettingNearbyFrameCount = 0
    }

    func startCallFallStruggle() {
        guard isAwaitingCallFallRescue,
              let sheepContainer else { return }

        sheepContainer.removeAction(forKey: "callFallStruggle")
        let wiggle = SCNAction.repeatForever(
            .sequence([
                .rotateBy(x: 0.11, y: 0, z: -0.10, duration: 0.12),
                .rotateBy(x: -0.22, y: 0, z: 0.20, duration: 0.18),
                .rotateBy(x: 0.11, y: 0, z: -0.10, duration: 0.12),
                .wait(duration: 0.12)
            ])
        )
        sheepContainer.runAction(wiggle, forKey: "callFallStruggle")
        setWalking(true)
    }

    func beginCallFallRescueGesture() {
        guard let sheepContainer else { return }
        callReactionTask?.cancel()
        let visibleTransform = sheepContainer.presentation.simdTransform
        sheepContainer.removeAction(forKey: "callGreeting")
        sheepContainer.removeAction(forKey: "callFallStruggle")
        sheepContainer.removeAction(forKey: "callFallRescueSettle")
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        sheepContainer.simdTransform = visibleTransform
        SCNTransaction.commit()
        rescueSheepStartEulerAngles = sheepContainer.eulerAngles
        rescueSheepStartPosition = sheepContainer.position
        rescueFallDirection = sheepContainer.eulerAngles.z >= 0 ? 1 : -1
        setWalking(false)
    }

    func advanceCallFallRescue(
        upwardTravel: CGFloat,
        requiredTravel: CGFloat
    ) {
        guard let sheepContainer,
              let fallenAngles = rescueSheepStartEulerAngles,
              let fallenPosition = rescueSheepStartPosition else { return }
        let rawProgress = min(1, max(0, upwardTravel / requiredTravel))
        if rawProgress >= 1 {
            completeCallFallRescue()
            return
        }

        // The drag supplies only the first part of the lift. The character
        // finishes standing under its own weight after the threshold.
        let easedProgress = rawProgress * rawProgress * (3 - 2 * rawProgress)
        let recoveryProgress = easedProgress * 0.70
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.045
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(
            name: .easeInEaseOut
        )
        sheepContainer.eulerAngles = SCNVector3(
            fallenAngles.x * (1 - Float(recoveryProgress)),
            fallenAngles.y,
            fallenAngles.z * (1 - Float(recoveryProgress))
        )
        sheepContainer.position = SCNVector3(
            fallenPosition.x + Float(rescueFallDirection * 0.018 * easedProgress),
            fallenPosition.y + Float(0.024 * easedProgress),
            fallenPosition.z
        )
        SCNTransaction.commit()
    }

    func cancelCallFallRescueGesture() {
        guard let sheepContainer,
              let fallenAngles = rescueSheepStartEulerAngles,
              let fallenPosition = rescueSheepStartPosition else {
            resetCallFallRescueTracking()
            return
        }
        resetCallFallRescueTracking()
        let returnToSide = SCNAction.group([
            .move(to: fallenPosition, duration: 0.30),
            .rotateTo(
                x: CGFloat(fallenAngles.x),
                y: CGFloat(fallenAngles.y),
                z: CGFloat(fallenAngles.z),
                duration: 0.30,
                usesShortestUnitArc: true
            )
        ])
        returnToSide.timingMode = .easeOut
        sheepContainer.runAction(
            returnToSide,
            forKey: "callFallRescueSettle"
        )
        callReactionTask?.cancel()
        callReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(310))
            guard !Task.isCancelled, let self else { return }
            startCallFallStruggle()
            callReactionTask = nil
        }
    }

    func completeCallFallRescue() {
        guard isAwaitingCallFallRescue,
              let sheepContainer else { return }
        isAwaitingCallFallRescue = false
        rescuePanRecognizer?.isEnabled = false
        sheepContainer.removeAction(forKey: "callFallStruggle")
        sheepContainer.removeAction(forKey: "callGreeting")
        setWalking(false)

        let visibleTransform = sheepContainer.presentation.simdTransform
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        sheepContainer.simdTransform = visibleTransform
        SCNTransaction.commit()

        let startingPosition = rescueSheepStartPosition
            ?? sheepContainer.presentation.position
        let standingY = callFallFloorY ?? startingPosition.y
        let yaw = rescueSheepStartEulerAngles?.y
            ?? sheepContainer.presentation.eulerAngles.y
        let overshootPosition = SCNVector3(
            startingPosition.x,
            standingY + 0.012,
            startingPosition.z
        )
        let standingPosition = SCNVector3(
            startingPosition.x,
            standingY,
            startingPosition.z
        )
        let standUp = SCNAction.group([
            .move(to: overshootPosition, duration: 0.48),
            .rotateTo(
                x: -0.025,
                y: CGFloat(yaw),
                z: -rescueFallDirection * 0.055,
                duration: 0.48,
                usesShortestUnitArc: true
            )
        ])
        standUp.timingMode = .easeOut
        let settle = SCNAction.group([
            .move(to: standingPosition, duration: 0.20),
            .rotateTo(
                x: 0,
                y: CGFloat(yaw),
                z: 0,
                duration: 0.20,
                usesShortestUnitArc: true
            )
        ])
        settle.timingMode = .easeInEaseOut
        sheepContainer.runAction(
            .sequence([standUp, settle]),
            forKey: "callFallRescueSettle"
        )
        resetCallFallRescueTracking()
        onCallFallStateChanged?(false)
        setHandTrackingEnabled(
            isHandTrackingRequestedByUI
                || isPettingDetectionEnabledRequested
        )

        callReactionTask?.cancel()
        callReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(720))
            guard !Task.isCancelled, let self else { return }
            onPettingDetected?()
            callReactionTask = nil
        }
    }

    func resetCallFallRescueTracking() {
        rescueTouchStartPoint = nil
        rescueSheepStartEulerAngles = nil
        rescueSheepStartPosition = nil
        rescueFallDirection = 1
    }

    func playPettingHappiness() {
        guard
            let sheepContainer,
            let model = sheepContainer.childNodes.first
        else { return }

        pettingReactionTask?.cancel()
        stopRoaming()
        setWalking(false)

        if let curiousNode, let curiousNodeBaseTransform {
            curiousNode.removeAllActions()
            curiousNode.transform = curiousNodeBaseTransform
            let nuzzleLeft = SCNAction.rotateBy(
                x: -0.10,
                y: 0,
                z: 0.16,
                duration: 0.18
            )
            let nuzzleRight = SCNAction.rotateBy(
                x: 0.20,
                y: 0,
                z: -0.32,
                duration: 0.26
            )
            let center = SCNAction.rotateBy(
                x: -0.10,
                y: 0,
                z: 0.16,
                duration: 0.18
            )
            curiousNode.runAction(
                .repeat(.sequence([nuzzleLeft, nuzzleRight, center]), count: 2),
                forKey: "pettingNuzzle"
            )
        }

        let hopUp = SCNAction.moveBy(x: 0, y: 0.028, z: 0, duration: 0.12)
        hopUp.timingMode = .easeOut
        let hopDown = SCNAction.moveBy(x: 0, y: -0.028, z: 0, duration: 0.14)
        hopDown.timingMode = .easeIn
        sheepContainer.runAction(
            .repeat(.sequence([hopUp, hopDown]), count: 3),
            forKey: "pettingHappyHop"
        )

        for (name, direction) in [("Ear_L", 1.0), ("Ear_R", -1.0)] {
            guard let ear = model.childNode(withName: name, recursively: true) else {
                continue
            }
            ear.runAction(
                .repeat(
                    .sequence([
                        .rotateBy(x: 0, y: 0, z: 0.30 * direction, duration: 0.10),
                        .rotateBy(x: 0, y: 0, z: -0.30 * direction, duration: 0.12)
                    ]),
                    count: 5
                ),
                forKey: "pettingHappyEar"
            )
        }
        showPettingHearts()

        pettingReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled, let self else { return }
            resetCuriousNode()
            pettingReactionTask = nil
            if isPlaced,
               isVisibleRequested,
               !isCloseUpRequested,
               !isEatingRequested,
               !isTrainingMenuPresentedRequested,
               !isHandTrainingActiveRequested {
                scheduleRoamingIfNeeded()
            }
        }
    }

    func showPettingHearts() {
        guard let sceneView, let curiousNode else { return }
        let origin = curiousNode.presentation.worldPosition

        for index in 0..<3 {
            let text = SCNText(string: "♥", extrusionDepth: 0.01)
            text.font = UIFont.systemFont(ofSize: 1, weight: .bold)
            text.flatness = 0.2
            text.firstMaterial?.diffuse.contents = UIColor(
                red: 1,
                green: 0.35 + (CGFloat(index) * 0.08),
                blue: 0.38,
                alpha: 1
            )
            text.firstMaterial?.lightingModel = .constant

            let heart = SCNNode(geometry: text)
            heart.scale = SCNVector3(0.055, 0.055, 0.055)
            heart.simdWorldPosition = SIMD3<Float>(
                origin.x + (Float(index - 1) * 0.075),
                origin.y + 0.08,
                origin.z
            )
            heart.constraints = [SCNBillboardConstraint()]
            heart.opacity = 0
            sceneView.scene.rootNode.addChildNode(heart)

            let delay = SCNAction.wait(duration: Double(index) * 0.13)
            let rise = SCNAction.group([
                .fadeIn(duration: 0.14),
                .moveBy(x: 0, y: 0.22 + (CGFloat(index) * 0.025), z: 0, duration: 0.9),
                .scale(to: 1.35, duration: 0.9)
            ])
            rise.timingMode = .easeOut
            heart.runAction(
                .sequence([delay, rise, .fadeOut(duration: 0.28), .removeFromParentNode()])
            )
        }
    }
}
