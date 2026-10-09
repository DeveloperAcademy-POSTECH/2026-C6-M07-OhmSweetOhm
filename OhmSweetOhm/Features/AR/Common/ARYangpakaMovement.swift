import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    func playCalledGreetingAndApproach() {
        guard let sheepContainer else { return }
        callReactionTask?.cancel()
        onCallFallStateChanged?(false)
        isAwaitingCallFallRescue = false
        rescuePanRecognizer?.isEnabled = false
        sheepContainer.removeAction(forKey: "callGreeting")
        sheepContainer.removeAction(forKey: "callFallStruggle")
        sheepContainer.removeAction(forKey: "callFallRescueSettle")
        let currentPosition = sheepContainer.presentation.simdPosition
        let currentYaw = sheepContainer.presentation.eulerAngles.y
        sheepContainer.simdPosition = SIMD3<Float>(
            currentPosition.x,
            callFallFloorY ?? currentPosition.y,
            currentPosition.z
        )
        sheepContainer.eulerAngles = SCNVector3(0, currentYaw, 0)
        resetCallFallRescueTracking()
        callFallFloorY = nil
        beginCalledApproach(mayFallDuringApproach: true)
    }
    func beginCalledApproach(
        mayFallDuringApproach: Bool = false
    ) {
        let shouldFall = mayFallDuringApproach && Bool.random()
        isApproachingCamera = true
        moveSheep(isCloseUp: true)
        isRoamingWalking = true
        setWalking(true)

        callReactionTask?.cancel()
        callReactionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(shouldFall ? 0.72 : 1.05))
            guard !Task.isCancelled, let self,
                  let sheepContainer = self.sheepContainer else { return }

            if shouldFall {
                let visibleTransform = sheepContainer.presentation.simdTransform
                sheepContainer.removeAction(forKey: "spatialMove")
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0
                sheepContainer.simdTransform = visibleTransform
                SCNTransaction.commit()

                isApproachingCamera = false
                isRoamingWalking = false
                setWalking(false)
                callFallFloorY = sheepContainer.simdPosition.y
                isAwaitingCallFallRescue = true
                rescuePanRecognizer?.isEnabled = true
                onCallFallStateChanged?(true)
                onCallFallDetected?()
                setHandTrackingEnabled(true)

                let fallDirection: CGFloat = Bool.random() ? 1 : -1
                let topple = SCNAction.rotateBy(
                    x: 0.08,
                    y: 0,
                    z: 1.42 * fallDirection,
                    duration: 0.26
                )
                topple.timingMode = .easeIn
                await sheepContainer.runAction(topple, forKey: "callGreeting")
                guard !Task.isCancelled else { return }
                startCallFallStruggle()
                callReactionTask = nil
                return
            }

            isApproachingCamera = false
            isRoamingWalking = false
            setWalking(isWalkingRequested)
            callReactionTask = nil
        }
    }
    func moveSheep(
        isCloseUp: Bool,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        guard let sheepContainer else { return }

        if isCloseUp {
            stopRoaming()
            let visibleTransform = sheepContainer.presentation.simdTransform
            sheepContainer.removeAllAnimations()
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            sheepContainer.simdTransform = visibleTransform
            SCNTransaction.commit()
        }

        let target: simd_float4x4
        if isCloseUp,
           let frame = sceneView?.session.currentFrame,
           let planeIdentifier = placementPlaneIdentifier,
           let plane = frame.anchors.first(where: {
               $0.identifier == planeIdentifier
           }) as? ARPlaneAnchor,
           let planeTarget = targetOnPlane(
               plane,
               cameraTransform: frame.camera.transform
           ) {
            target = planeTarget
        } else if let frame = sceneView?.session.currentFrame,
                  let planeIdentifier = placementPlaneIdentifier,
                  let plane = frame.anchors.first(where: {
                      $0.identifier == planeIdentifier
                  }) as? ARPlaneAnchor,
                  let nearbyPosition = placementPosition(
                      on: plane,
                      cameraPosition: frame.camera.transform.columns.3
                  ),
                  horizontalDistance(
                      nearbyPosition,
                      frame.camera.transform.columns.3
                  ) <= 1.9 {
            target = uprightFacingTransform(
                position: nearbyPosition,
                cameraPosition: frame.camera.transform.columns.3
            )
        } else if isCloseUp,
                  let frame = sceneView?.session.currentFrame,
                  let homeTransform {
            // The original plane anchor can disappear while tracking
            // continues. Keep running toward the live camera position,
            // using the last known floor height instead of walking home.
            let camera = frame.camera.transform.columns.3
            let current = sheepContainer.presentation.simdWorldPosition
            let towardCamera = SIMD2<Float>(
                camera.x - current.x,
                camera.z - current.z
            )
            let distance = simd_length(towardCamera)
            let direction = distance > 0.001
                ? towardCamera / distance
                : SIMD2<Float>(0, -1)
            let destination = SIMD4<Float>(
                camera.x - direction.x * 0.34,
                homeTransform.columns.3.y,
                camera.z - direction.y * 0.34,
                1
            )
            target = uprightFacingTransform(
                position: destination,
                cameraPosition: camera
            )
        } else if let homeTransform {
            target = homeTransform
        } else {
            return
        }

        walkSheep(
            to: target,
            duration: isCloseUp ? 1.05 : 1.8,
            completion: completion
        )

        if !isCloseUp {
            isRoamingWalking = true
            setWalking(true)
            scheduleRoamingIfNeeded()
        }
    }
    func scheduleRoamingIfNeeded() {
        guard roamingTask == nil,
              !isEverydayInvitationActive,
              !isFollowingSnack,
              discoveryTask == nil,
              walkFeedingTask == nil,
              trainingWaitTask == nil,
              !isHandTrainingActiveRequested,
              !isTrainingMenuPresentedRequested else { return }

        roamingTask = Task { @MainActor [weak self] in
            guard let self else { return }

            try? await Task.sleep(for: .milliseconds(1_800))
            while !Task.isCancelled,
                  isPlaced,
                  !isCloseUpRequested,
                  !isEatingRequested,
                  !isHandTrainingActiveRequested,
                  !isTrainingMenuPresentedRequested,
                  isVisibleRequested {
                guard
                    let frame = sceneView?.session.currentFrame,
                    let planeIdentifier = placementPlaneIdentifier,
                    let plane = frame.anchors.first(where: {
                        $0.identifier == planeIdentifier
                    }) as? ARPlaneAnchor,
                    let target = randomRoamingTarget(
                        on: plane,
                        cameraTransform: frame.camera.transform
                    )
                else {
                    try? await Task.sleep(for: .milliseconds(300))
                    continue
                }

                resetCuriousNode()
                resetSearchBody()
                isRoamingWalking = true
                setWalking(true)

                let destination = SIMD3<Float>(
                    target.columns.3.x,
                    target.columns.3.y,
                    target.columns.3.z
                )
                let distance = simd_distance(
                    sheepContainer?.presentation.simdPosition ?? destination,
                    destination
                )
                let speed: Float = isWalkModeActiveRequested ? 0.13 : 0.10
                let moveDuration = min(
                    15.0,
                    max(5.5, Double(distance / speed))
                )
                walkSheep(to: target, duration: moveDuration)

                try? await Task.sleep(for: .seconds(moveDuration))
                guard !Task.isCancelled else { return }

                isRoamingWalking = false
                setWalking(isWalkingRequested)
                if isWalkModeActiveRequested {
                    playSearchingMotion()
                } else {
                    playCuriousLook()
                }
                let pauseDuration = isWalkModeActiveRequested ? 2.6 : 2.0
                try? await Task.sleep(for: .seconds(pauseDuration))
                if isWalkModeActiveRequested {
                    onSearchingMotionChanged?(false)
                }
            }

            isRoamingWalking = false
            setWalking(isWalkingRequested)
            roamingTask = nil
        }
    }
    func stopRoaming() {
        let wasRoaming = roamingTask != nil || isRoamingWalking
        roamingTask?.cancel()
        roamingTask = nil
        onSearchingMotionChanged?(false)
        isRoamingWalking = false
        if wasRoaming {
            resetCuriousNode()
            resetSearchBody()
        }

        if let sheepContainer,
           sheepContainer.action(forKey: "spatialMove") != nil {
            let visibleTransform = sheepContainer.presentation.simdTransform
            sheepContainer.removeAction(forKey: "spatialMove")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            sheepContainer.simdTransform = visibleTransform
            SCNTransaction.commit()
        }
        setWalking(
            (isWalkingRequested || isHandSniffing || isHandFollowMoving)
                && !isEatingRequested
        )
    }
    func playSnackExcitement() {
        guard let model = sheepContainer?.childNodes.first else { return }
        let up = SCNAction.moveBy(x: 0, y: 0.035, z: 0, duration: 0.13)
        up.timingMode = .easeOut
        let down = SCNAction.moveBy(x: 0, y: -0.035, z: 0, duration: 0.15)
        down.timingMode = .easeIn
        model.runAction(
            .repeat(.sequence([up, down]), count: 2),
            forKey: "snackExcitement"
        )
    }
    func followSnack(at point: CGPoint) {
        guard let sceneView, let sheepContainer,
              sceneView.bounds.contains(point),
              let frame = sceneView.session.currentFrame else { return }

        if lastSnackGazePoint.map({ hypot($0.x - point.x, $0.y - point.y) > 18 }) ?? true,
           let curiousNode, let curiousNodeBaseTransform {
            lastSnackGazePoint = point
            curiousNode.removeAction(forKey: "curiousLook")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.17
            curiousNode.transform = curiousNodeBaseTransform
            curiousNode.eulerAngles.y += Float(
                (0.5 - point.x / sceneView.bounds.width) * 0.55
            )
            curiousNode.eulerAngles.x += Float(
                (point.y / sceneView.bounds.height - 0.5) * 0.25
            )
            SCNTransaction.commit()
        }

        // A screen point is only a lure when it lands on the detected floor.
        guard let query = sceneView.raycastQuery(
            from: point,
            allowing: .existingPlaneGeometry,
            alignment: .horizontal
        ), let hit = sceneView.session.raycast(query).first(where: { result in
            guard let placementPlaneIdentifier else { return false }
            return result.anchor?.identifier == placementPlaneIdentifier
        }) else { return }

        let targetPosition = hit.worldTransform.columns.3
        let cameraPosition = frame.camera.transform.columns.3
        guard horizontalDistance(targetPosition, cameraPosition) < 2 else { return }
        let now = Date()
        let target = SIMD3<Float>(
            targetPosition.x,
            targetPosition.y,
            targetPosition.z
        )
        guard now.timeIntervalSince(lastSnackPursuitDate) > 0.72,
              lastSnackTarget.map({ simd_distance($0, target) > 0.18 }) ?? true
        else { return }

        let start = sheepContainer.presentation.simdPosition
        let direction = target - start
        let distance = simd_length(direction)
        guard distance > 0.22 else {
            setWalking(false)
            return
        }
        let destination = target - (direction / distance) * 0.18
        lastSnackPursuitDate = now
        lastSnackTarget = target
        isRoamingWalking = true
        setWalking(true)
        walkSheep(
            to: uprightFacingTransform(
                position: SIMD4<Float>(destination.x, destination.y, destination.z, 1),
                cameraPosition: targetPosition
            ),
            duration: max(0.65, min(1.35, TimeInterval(distance / 0.42)))
        )
    }
    func endSnackPursuit() {
        isFollowingSnack = false
        lastSnackTarget = nil
        lastSnackGazePoint = nil
        isRoamingWalking = false
        if let sheepContainer,
           sheepContainer.action(forKey: "spatialMove") != nil {
            let visibleTransform = sheepContainer.presentation.simdTransform
            sheepContainer.removeAction(forKey: "spatialMove")
            sheepContainer.simdTransform = visibleTransform
        }
        setWalking(false)
        if !isHandTrainingActiveRequested,
           !isHandCommandTrainingActiveRequested,
           !isTrainingMenuPresentedRequested,
           !isEatingRequested {
            scheduleRoamingIfNeeded()
        }
    }
    func walkSheep(
        to target: simd_float4x4,
        duration: TimeInterval,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        guard let sheepContainer else { return }

        sheepContainer.removeAction(forKey: "spatialMove")
        let start = sheepContainer.presentation.simdPosition
        let destination = SIMD3<Float>(
            target.columns.3.x,
            target.columns.3.y,
            target.columns.3.z
        )
        let distance = simd_distance(start, destination)
        guard distance > 0.002 else {
            let targetYaw = atan2(target.columns.2.x, target.columns.2.z)
            sheepContainer.runAction(
                .rotateTo(
                    x: 0,
                    y: CGFloat(targetYaw),
                    z: 0,
                    duration: min(0.28, duration),
                    usesShortestUnitArc: true
                ),
                forKey: "spatialMove",
                completionHandler: {
                    Task { @MainActor in completion?() }
                }
            )
            return
        }

        let stepCount = max(4, min(12, Int(ceil(distance / 0.075))))
        let movement = destination - start
        let movementYaw = atan2(movement.x, movement.z)
        let finalYaw = atan2(target.columns.2.x, target.columns.2.z)
        let turnDuration = min(0.42, max(0.18, duration * 0.14))
        let finishTurnDuration = min(0.24, duration * 0.10)
        let walkingDuration = max(
            0.4,
            duration - turnDuration - finishTurnDuration
        )
        let halfStepDuration = walkingDuration / Double(stepCount * 2)

        let turn = SCNAction.rotateTo(
            x: 0,
            y: CGFloat(movementYaw),
            z: 0,
            duration: turnDuration,
            usesShortestUnitArc: true
        )
        turn.timingMode = .easeInEaseOut

        var steps: [SCNAction] = [turn]
        for index in 1...stepCount {
            let previousProgress = Float(index - 1) / Float(stepCount)
            let progress = Float(index) / Float(stepCount)
            let midpointProgress = (previousProgress + progress) * 0.5
            var midpoint = start
                + ((destination - start) * midpointProgress)
            midpoint.y += 0.022
            let endpoint = start + ((destination - start) * progress)

            let lift = SCNAction.move(
                to: SCNVector3(midpoint),
                duration: halfStepDuration
            )
            lift.timingMode = .easeOut
            let land = SCNAction.move(
                to: SCNVector3(endpoint),
                duration: halfStepDuration * 0.82
            )
            land.timingMode = .easeIn
            let beat = SCNAction.wait(
                duration: halfStepDuration * 0.18
            )
            steps.append(contentsOf: [lift, land, beat])
        }

        let finishTurn = SCNAction.rotateTo(
            x: 0,
            y: CGFloat(finalYaw),
            z: 0,
            duration: finishTurnDuration,
            usesShortestUnitArc: true
        )
        finishTurn.timingMode = .easeInEaseOut
        steps.append(finishTurn)

        sheepContainer.runAction(
            .sequence(steps),
            forKey: "spatialMove",
            completionHandler: {
                Task { @MainActor in completion?() }
            }
        )
    }
    func randomRoamingTarget(
        on plane: ARPlaneAnchor,
        cameraTransform: simd_float4x4
    ) -> simd_float4x4? {
        guard let sheepContainer else { return nil }

        let margin: Float = 0.10
        let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
        let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
        guard halfWidth > 0.02, halfDepth > 0.02 else { return nil }

        let cameraPosition = cameraTransform.columns.3
        var worldTarget: SIMD4<Float>?
        for _ in 0..<24 {
            let localTarget = SIMD4<Float>(
                Float.random(
                    in: (plane.center.x - halfWidth)...(plane.center.x + halfWidth)
                ),
                plane.center.y,
                Float.random(
                    in: (plane.center.z - halfDepth)...(plane.center.z + halfDepth)
                ),
                1
            )
            let candidate = simd_mul(plane.transform, localTarget)
            if horizontalDistance(candidate, cameraPosition) <= 1.9 {
                worldTarget = candidate
                break
            }
        }

        if worldTarget == nil {
            worldTarget = placementPosition(
                on: plane,
                cameraPosition: cameraPosition
            )
        }
        guard let worldTarget,
              horizontalDistance(worldTarget, cameraPosition) <= 2 else {
            return nil
        }
        let currentPosition = sheepContainer.presentation.simdWorldTransform.columns.3
        let forwardPoint = SIMD4<Float>(
            worldTarget.x + (worldTarget.x - currentPosition.x),
            worldTarget.y,
            worldTarget.z + (worldTarget.z - currentPosition.z),
            1
        )

        return uprightFacingTransform(
            position: worldTarget,
            cameraPosition: forwardPoint
        )
    }
    func playCuriousLook() {
        guard let curiousNode else { return }

        resetCuriousNode()

        let lookLeft = SCNAction.rotateBy(
            x: 0,
            y: 0.28,
            z: 0,
            duration: 0.24
        )
        let lookRight = SCNAction.rotateBy(
            x: 0,
            y: -0.56,
            z: 0,
            duration: 0.42
        )
        let center = SCNAction.rotateBy(
            x: 0,
            y: 0.28,
            z: 0,
            duration: 0.24
        )
        curiousNode.runAction(
            .sequence([
                lookLeft,
                .wait(duration: 0.16),
                lookRight,
                .wait(duration: 0.16),
                center
            ]),
            forKey: "curiousLook"
        )
    }
    func resetCuriousNode() {
        guard let curiousNode else { return }
        curiousNode.removeAction(forKey: "curiousLook")
        curiousNode.removeAction(forKey: "handTrainingNibble")
        if let curiousNodeBaseTransform {
            curiousNode.transform = curiousNodeBaseTransform
        }
    }
}
