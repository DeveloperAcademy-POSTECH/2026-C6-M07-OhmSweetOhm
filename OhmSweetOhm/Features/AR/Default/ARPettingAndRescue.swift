import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    @objc
    func handleRescuePan(_ recognizer: UIPanGestureRecognizer) {
        guard isAwaitingCallFallRescue,
              let sceneView,
              let sheepContainer else { return }

        let location = recognizer.location(in: sceneView)
        switch recognizer.state {
        case .began:
            let body = sceneView.projectPoint(
                sheepContainer.presentation.worldPosition
            )
            let bodyPoint = CGPoint(x: CGFloat(body.x), y: CGFloat(body.y))
            let isNearBody = hypot(
                location.x - bodyPoint.x,
                location.y - bodyPoint.y
            ) <= 160
            let isNearFace = lastReportedFaceScreenPoint.map {
                hypot(location.x - $0.x, location.y - $0.y) <= 160
            } ?? false
            guard isNearBody || isNearFace else { return }

            rescuePinchStartPoint = nil
            rescueTouchStartPoint = location
            beginCallFallRescueGesture()
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .changed:
            guard let startPoint = rescueTouchStartPoint else { return }
            advanceCallFallRescue(
                upwardTravel: startPoint.y - location.y,
                requiredTravel: 48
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

    func handleCallFallRescueHand(at normalizedPoint: CGPoint) {
        guard isAwaitingCallFallRescue,
              let sceneView,
              let facePoint = lastReportedFaceScreenPoint else { return }

        let handPoint = CGPoint(
            x: normalizedPoint.x * sceneView.bounds.width,
            y: (1 - normalizedPoint.y) * sceneView.bounds.height
        )
        rescuePinchMissingFrameCount = 0

        if rescuePinchStartPoint == nil {
            guard hypot(
                handPoint.x - facePoint.x,
                handPoint.y - facePoint.y
            ) <= 190 else { return }

            rescuePinchStartPoint = handPoint
            beginCallFallRescueGesture()
            return
        }

        guard let startPoint = rescuePinchStartPoint else { return }
        advanceCallFallRescue(
            upwardTravel: startPoint.y - handPoint.y,
            requiredTravel: 55
        )
    }

    func handleCallFallRescueHandMissing() {
        guard isAwaitingCallFallRescue,
              rescuePinchStartPoint != nil,
              rescueTouchStartPoint == nil else { return }
        rescuePinchMissingFrameCount += 1
        guard rescuePinchMissingFrameCount >= 8 else { return }
        cancelCallFallRescueGesture()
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
        setWalking(false)
    }

    func advanceCallFallRescue(
        upwardTravel: CGFloat,
        requiredTravel: CGFloat
    ) {
        guard let sheepContainer,
              let fallenAngles = rescueSheepStartEulerAngles else { return }
        let progress = min(1, max(0, upwardTravel / requiredTravel))
        if progress >= 1 {
            completeCallFallRescue()
            return
        }

        // The user's lift is only a nudge; the sheep finishes standing itself.
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.07
        sheepContainer.eulerAngles = SCNVector3(
            fallenAngles.x * (1 - Float(progress) * 0.55),
            fallenAngles.y,
            fallenAngles.z * (1 - Float(progress) * 0.55)
        )
        SCNTransaction.commit()
    }

    func cancelCallFallRescueGesture() {
        guard let sheepContainer,
              let fallenAngles = rescueSheepStartEulerAngles else {
            resetCallFallRescueTracking()
            return
        }
        resetCallFallRescueTracking()
        let returnToSide = SCNAction.rotateTo(
            x: CGFloat(fallenAngles.x),
            y: CGFloat(fallenAngles.y),
            z: CGFloat(fallenAngles.z),
            duration: 0.18,
            usesShortestUnitArc: true
        )
        returnToSide.timingMode = .easeOut
        sheepContainer.runAction(
            returnToSide,
            forKey: "callFallRescueSettle"
        )
        callReactionTask?.cancel()
        callReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(190))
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

        let currentPosition = sheepContainer.presentation.simdPosition
        let floorY = callFallFloorY ?? currentPosition.y
        let settlePosition = SCNVector3(
            currentPosition.x,
            floorY,
            currentPosition.z
        )
        let settle = SCNAction.group([
            .move(to: settlePosition, duration: 0.48),
            .rotateTo(
                x: 0,
                y: CGFloat(sheepContainer.presentation.eulerAngles.y),
                z: 0,
                duration: 0.48,
                usesShortestUnitArc: true
            )
        ])
        settle.timingMode = .easeInEaseOut
        sheepContainer.runAction(settle, forKey: "callFallRescueSettle")
        resetCallFallRescueTracking()
        onCallFallStateChanged?(false)
        setHandTrackingEnabled(
            isHandTrackingRequestedByUI
                || isPettingDetectionEnabledRequested
        )

        callReactionTask?.cancel()
        callReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            onPettingDetected?()
            callReactionTask = nil
        }
    }

    func resetCallFallRescueTracking() {
        rescuePinchStartPoint = nil
        rescueTouchStartPoint = nil
        rescueSheepStartEulerAngles = nil
        rescuePinchMissingFrameCount = 0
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
