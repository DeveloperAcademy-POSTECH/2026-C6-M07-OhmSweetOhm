import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    func visibleTrainingPaw(side: Float) -> SCNNode? {
        guard isYangpakaModel, let sheepContainer else { return nil }
        let name = side > 0 ? "VisibleTrainingPaw_R" : "VisibleTrainingPaw_L"
        if let existing = sheepContainer.childNode(withName: name, recursively: false) {
            return existing
        }

        // Yangpaka has one skinned wool mesh and no elbow joint. This short
        // sleeve starts inside the body so its visible paw stays connected.
        let root = SCNNode()
        root.name = name
        root.simdPosition = SIMD3<Float>(side * 0.115, 0.28, 0.025)
        let tip = SIMD3<Float>(-side * 0.075, 0.018, 0.195)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(
            red: 0.085, green: 0.078, blue: 0.08, alpha: 1
        )
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.94

        let sleeve = SCNNode(geometry: SCNCapsule(
            capRadius: 0.026,
            height: CGFloat(simd_length(tip))
        ))
        sleeve.geometry?.firstMaterial = material
        sleeve.simdPosition = tip * 0.5
        sleeve.simdOrientation = simd_quatf(
            from: SIMD3<Float>(0, 1, 0),
            to: simd_normalize(tip)
        )
        root.addChildNode(sleeve)

        let palm = SCNNode(geometry: SCNSphere(radius: 0.037))
        palm.geometry?.firstMaterial = material
        palm.simdPosition = tip
        palm.scale = SCNVector3(1.05, 0.86, 0.68)
        root.addChildNode(palm)
        root.opacity = 0
        sheepContainer.addChildNode(root)
        return root
    }

    func followHandTrainingSnack(at point: CGPoint) {
        guard let sceneView,
              sceneView.bounds.contains(point),
              let model = sheepContainer?.childNodes.first,
              let paw = model.childNode(withName: "Arm_R", recursively: true)
                ?? model.childNode(withName: "Foot_R", recursively: true) else { return }

        latestHandTrainingSnackPoint = point
        if lastSnackGazePoint.map({ hypot($0.x - point.x, $0.y - point.y) > 16 }) ?? true,
           let curiousNode, let curiousNodeBaseTransform {
            lastSnackGazePoint = point
            curiousNode.removeAction(forKey: "curiousLook")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.16
            curiousNode.transform = curiousNodeBaseTransform
            curiousNode.eulerAngles.y += Float(
                (0.5 - point.x / sceneView.bounds.width) * 0.55
            )
            curiousNode.eulerAngles.x += Float(
                (point.y / sceneView.bounds.height - 0.5) * 0.25
            )
            SCNTransaction.commit()
        }

        guard !isHandTrainingSnackPawRaised else { return }
        isHandTrainingSnackPawRaised = true
        handTrainingSnackPawBaseTransform = paw.presentation.transform
        let reach = SCNAction.group([
            .moveBy(x: -0.07, y: 0.03, z: 0.13, duration: 0.32),
            .rotateBy(x: -0.60, y: 0, z: -0.60, duration: 0.32)
        ])
        reach.timingMode = .easeOut
        paw.runAction(reach, forKey: "handTrainingSnackReach")

        let tapForward = SCNAction.group([
            .moveBy(x: -0.025, y: 0.008, z: 0.045, duration: 0.13),
            .rotateBy(x: -0.08, y: 0, z: -0.10, duration: 0.13)
        ])
        tapForward.timingMode = .easeIn
        let tapBack = SCNAction.group([
            .moveBy(x: 0.025, y: -0.008, z: -0.045, duration: 0.16),
            .rotateBy(x: 0.08, y: 0, z: 0.10, duration: 0.16)
        ])
        tapBack.timingMode = .easeOut
        let contact = SCNAction.run { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      let sceneView = self.sceneView,
                      let point = self.latestHandTrainingSnackPoint,
                      let face = self.curiousNode?.presentation.worldPosition else { return }
                let projected = sceneView.projectPoint(face)
                guard hypot(CGFloat(projected.x) - point.x,
                            CGFloat(projected.y) - point.y) < 135 else { return }
                self.onTrainingSnackPoked?()
            }
        }
        let tap = SCNAction.sequence([
            tapForward, contact, tapBack, .wait(duration: 0.36)
        ])
        paw.runAction(
            .sequence([.wait(duration: 0.32), .repeatForever(tap)]),
            forKey: "handTrainingSnackTap"
        )

        if let visiblePaw = visibleTrainingPaw(side: 1) {
            visiblePaw.removeAllActions()
            visiblePaw.runAction(.fadeIn(duration: 0.2))
            let touch = SCNAction.rotateBy(
                x: -0.11, y: -0.07, z: 0, duration: 0.13
            )
            let retract = SCNAction.rotateBy(
                x: 0.11, y: 0.07, z: 0, duration: 0.16
            )
            visiblePaw.runAction(
                .sequence([
                    .wait(duration: 0.32),
                    .repeatForever(.sequence([
                        touch, retract, .wait(duration: 0.36)
                    ]))
                ]),
                forKey: "trainingSnackVisibleTap"
            )
        }
    }

    func stopHandTrainingSnackPoking(animated: Bool = true) {
        latestHandTrainingSnackPoint = nil
        guard isHandTrainingSnackPawRaised,
              let model = sheepContainer?.childNodes.first,
              let paw = model.childNode(withName: "Arm_R", recursively: true)
                ?? model.childNode(withName: "Foot_R", recursively: true),
              let handTrainingSnackPawBaseTransform else { return }
        isHandTrainingSnackPawRaised = false
        self.handTrainingSnackPawBaseTransform = nil
        paw.removeAction(forKey: "handTrainingSnackReach")
        paw.removeAction(forKey: "handTrainingSnackTap")
        if let visiblePaw = visibleTrainingPaw(side: 1) {
            visiblePaw.removeAllActions()
            visiblePaw.runAction(.fadeOut(duration: animated ? 0.18 : 0))
            visiblePaw.eulerAngles = SCNVector3Zero
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.18 : 0
        paw.transform = handTrainingSnackPawBaseTransform
        SCNTransaction.commit()
    }

    func moveSheepToHandCommandFocusPosition() {
        guard let sceneView,
              let sheepContainer,
              let frame = sceneView.session.currentFrame,
              let placementPlaneIdentifier,
              let plane = frame.anchors.compactMap({ $0 as? ARPlaneAnchor }).first(where: {
                  $0.identifier == placementPlaneIdentifier
              }),
              let target = targetOnPlane(
                  plane,
                  cameraTransform: frame.camera.transform,
                  preferredCameraDistance: 0.58
              ) else { return }

        stopRoaming()
        isHandCommandFocusMoving = true
        isRoamingWalking = true
        let distance = simd_distance(
            sheepContainer.presentation.simdPosition,
            SIMD3<Float>(target.columns.3.x, target.columns.3.y, target.columns.3.z)
        )
        let duration = min(2.3, max(0.75, TimeInterval(distance / 0.35)))
        walkSheep(to: target, duration: duration) { [weak self] in
            guard let self else { return }
            self.isHandCommandFocusMoving = false
            self.isRoamingWalking = false
            self.setWalking(false)
        }
        setWalking(true)
    }

    func playTrainingClap() {
        guard let sheepContainer,
              let model = sheepContainer.childNodes.first,
              let leftArm = model.childNode(withName: "Arm_L", recursively: true),
              let rightArm = model.childNode(withName: "Arm_R", recursively: true)
        else { return }

        stopRoaming()
        setWalking(false)
        trainingClapExpressionUntil = CACurrentMediaTime() + 1.3

        if let frame = sceneView?.session.currentFrame {
            let position = sheepContainer.presentation.simdWorldPosition
            let camera = frame.camera.transform.columns.3
            let yaw = atan2(camera.x - position.x, camera.z - position.z)
            sheepContainer.runAction(
                .rotateTo(
                    x: 0, y: CGFloat(yaw), z: 0,
                    duration: 0.16, usesShortestUnitArc: true
                ),
                forKey: "trainingClapFacing"
            )
        }

        // Keep the shoulder joints close to the body. Large bone translations
        // pull this single-piece paw mesh away from the wool silhouette.
        for (arm, direction) in [(leftArm, 1.0), (rightArm, -1.0)] {
            let prepare = SCNAction.group([
                .moveBy(x: 0.07 * direction, y: 0.025, z: 0.12, duration: 0.18),
                .rotateBy(x: -0.68, y: 0, z: 0.72 * direction, duration: 0.18)
            ])
            prepare.timingMode = .easeOut
            let touch = SCNAction.group([
                .moveBy(x: 0.045 * direction, y: 0, z: 0.02, duration: 0.15),
                .rotateBy(x: 0, y: 0, z: 0.48 * direction, duration: 0.15)
            ])
            touch.timingMode = .easeIn
            let release = SCNAction.group([
                .moveBy(x: -0.045 * direction, y: 0, z: -0.02, duration: 0.15),
                .rotateBy(x: 0, y: 0, z: -0.48 * direction, duration: 0.15)
            ])
            release.timingMode = .easeOut
            let settle = SCNAction.group([
                .moveBy(x: -0.07 * direction, y: -0.025, z: -0.12, duration: 0.20),
                .rotateBy(x: 0.68, y: 0, z: -0.72 * direction, duration: 0.20)
            ])
            settle.timingMode = .easeInEaseOut
            arm.runAction(
                .sequence([prepare, .repeat(.sequence([touch, release]), count: 3), settle]),
                forKey: "trainingClap"
            )
        }
        for side: Float in [-1, 1] {
            guard let visiblePaw = visibleTrainingPaw(side: side) else { continue }
            visiblePaw.removeAllActions()
            visiblePaw.eulerAngles = SCNVector3Zero
            let touch = SCNAction.rotateBy(
                x: 0, y: CGFloat(-0.18 * side), z: 0, duration: 0.15
            )
            let release = SCNAction.rotateBy(
                x: 0, y: CGFloat(0.18 * side), z: 0, duration: 0.15
            )
            visiblePaw.runAction(
                .sequence([
                    .fadeIn(duration: 0.18),
                    .repeat(.sequence([touch, release]), count: 3),
                    .fadeOut(duration: 0.20)
                ]),
                forKey: "visibleTrainingClap"
            )
        }

        let bounce = SCNAction.sequence([
            .moveBy(x: 0, y: 0.014, z: 0, duration: 0.10),
            .moveBy(x: 0, y: -0.014, z: 0, duration: 0.11)
        ])
        sheepContainer.runAction(
            .sequence([.wait(duration: 0.18), .repeat(bounce, count: 3)]),
            forKey: "trainingClapBounce"
        )

        if let head = curiousNode {
            head.runAction(
                .sequence([
                    .rotateBy(x: -0.10, y: 0, z: 0, duration: 0.18),
                    .wait(duration: 0.66),
                    .rotateBy(x: 0.10, y: 0, z: 0, duration: 0.20)
                ]),
                forKey: "trainingClapHead"
            )
        }
        for (name, direction) in [("Ear_L", 1.0), ("Ear_R", -1.0)] {
            guard let ear = model.childNode(withName: name, recursively: true) else { continue }
            let wiggle = SCNAction.sequence([
                .rotateBy(x: 0, y: 0, z: 0.16 * direction, duration: 0.13),
                .rotateBy(x: 0, y: 0, z: -0.16 * direction, duration: 0.13)
            ])
            ear.runAction(.repeat(wiggle, count: 3), forKey: "trainingClapEar")
        }
        onTrainingClap?()
    }

    func presentHandOffer() {
        guard let model = sheepContainer?.childNodes.first else { return }
        stopHandSniff()
        stopFollowingHand()
        hasSniffedCurrentHand = false
        stopTrainingWait()
        stopRoaming()
        setWalking(false)
        handPawAttemptTask?.cancel()
        handPawAttemptTask = nil
        didCompleteHandGesture = false
        latestOpenPalmPoint = nil

        let paw = model.childNode(withName: "Arm_R", recursively: true)
            ?? model.childNode(withName: "Foot_R", recursively: true)
        offeredPawNode = paw
        if offeredPawBaseTransform == nil {
            offeredPawBaseTransform = paw?.transform
        }
        guard let paw, let offeredPawBaseTransform else { return }
        paw.removeAction(forKey: "handOffer")
        paw.transform = offeredPawBaseTransform
        model.removeAction(forKey: "handOfferBody")
        if let modelBaseTransform {
            model.transform = modelBaseTransform
        }

        let bodyScale: CGFloat = isEverydayInvitationActive ? 0.4
            : (handTrainingRound == 0 ? 1 : (handTrainingRound == 1 ? 0.7 : 0.4))
        let leanBack = SCNAction.group([
            .moveBy(x: 0, y: 0, z: -0.028 * bodyScale, duration: 0.20),
            .rotateBy(x: -0.08 * bodyScale, y: 0, z: 0, duration: 0.20)
        ])
        let reachForward = SCNAction.group([
            .moveBy(x: 0, y: 0.012 * bodyScale, z: 0.052 * bodyScale, duration: 0.31),
            .rotateBy(x: 0.14 * bodyScale, y: 0, z: 0, duration: 0.31)
        ])
        let settle = SCNAction.group([
            .moveBy(x: 0, y: -0.012 * bodyScale, z: -0.024 * bodyScale, duration: 0.30),
            .rotateBy(x: -0.06 * bodyScale, y: 0, z: 0, duration: 0.30)
        ])
        model.runAction(
            .sequence([leanBack, reachForward, settle]),
            forKey: "handOfferBody"
        )
        for (name, direction) in [("Ear_L", 1.0), ("Ear_R", -1.0)] {
            model.childNode(withName: name, recursively: true)?.runAction(
                .sequence([
                    .rotateBy(x: 0, y: 0, z: 0.18 * direction, duration: 0.14),
                    .rotateBy(x: 0, y: 0, z: -0.18 * direction, duration: 0.23)
                ]),
                forKey: "handOfferEar"
            )
        }
        playCuriousLook()
        startHandInvitation()
    }
    func scheduleEverydayHandInvitationIfNeeded() {
        guard isHandGestureLearnedRequested,
              isPettingDetectionEnabledRequested,
              isPlaced,
              !isWalkModeActiveRequested,
              !isHandTrainingActiveRequested,
              !isTrainingMenuPresentedRequested,
              !isCloseUpRequested,
              !isEatingRequested,
              !isEverydayInvitationActive,
              everydayInvitationTask == nil,
              Date() >= everydayInvitationCooldownUntil else { return }
        everydayInvitationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(35))
            guard !Task.isCancelled, let self else { return }
            everydayInvitationTask = nil
            guard isHandGestureLearnedRequested,
                  isPettingDetectionEnabledRequested,
                  !isWalkModeActiveRequested,
                  !isHandTrainingActiveRequested,
                  !isTrainingMenuPresentedRequested,
                  !isCloseUpRequested,
                  !isEatingRequested else { return }
            startEverydayHandInvitation()
        }
    }
    func startEverydayHandInvitation() {
        guard isHandGestureLearnedRequested,
              isPettingDetectionEnabledRequested,
              isPlaced,
              !isEverydayInvitationActive else { return }
        everydayInvitationTask?.cancel()
        everydayInvitationTask = nil
        isEverydayInvitationActive = true
        stopRoaming()
        presentHandOffer()
        everydayInvitationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(11))
            guard !Task.isCancelled else { return }
            self?.endEverydayHandInvitationIfNeeded()
        }
    }
    func endEverydayHandInvitationIfNeeded() {
        everydayInvitationTask?.cancel()
        everydayInvitationTask = nil
        guard isEverydayInvitationActive else { return }
        isEverydayInvitationActive = false
        everydayInvitationCooldownUntil = Date().addingTimeInterval(60)
        openPalmFrameCount = 0
        latestOpenPalmPoint = nil
        resetHandTrainingPose()
        scheduleRoamingIfNeeded()
    }
    func startHandInvitation() {
        guard let paw = offeredPawNode,
              let offeredPawBaseTransform,
              paw.action(forKey: "handInvite") == nil else { return }
        paw.transform = offeredPawBaseTransform
        let scale: CGFloat = isEverydayInvitationActive ? 0.62 : handTrainingRound == 0
            ? 1.0 : (handTrainingRound == 1 ? 0.82 : 0.62)
        let lift = SCNAction.group([
            .moveBy(x: 0, y: 0.10 * scale, z: 0.14 * scale, duration: 0.36),
            .rotateBy(x: -0.43 * scale, y: 0, z: -0.12, duration: 0.36)
        ])
        let lower = SCNAction.group([
            .moveBy(x: 0, y: -0.10 * scale, z: -0.14 * scale, duration: 0.34),
            .rotateBy(x: 0.43 * scale, y: 0, z: 0.12, duration: 0.34)
        ])
        let wiggle = SCNAction.sequence([
            .rotateBy(x: 0, y: 0, z: 0.08 * scale, duration: 0.13),
            .rotateBy(x: 0, y: 0, z: -0.16 * scale, duration: 0.17),
            .rotateBy(x: 0, y: 0, z: 0.08 * scale, duration: 0.13)
        ])
        if handTrainingRound >= 2 || isEverydayInvitationActive {
            paw.runAction(lift, forKey: "handInvite")
        } else {
            paw.runAction(
                .repeatForever(.sequence([
                lift,
                .wait(duration: 0.18),
                wiggle,
                .wait(duration: 0.75),
                lower,
                .wait(duration: 1.6)
                ])),
                forKey: "handInvite"
            )
        }
    }
    func playHandInvitationHint(level: Int) {
        guard level <= 2,
              let paw = offeredPawNode,
              let offeredPawBaseTransform else { return }
        paw.removeAction(forKey: "handInvite")
        paw.transform = offeredPawBaseTransform
        let emphasis: CGFloat = level == 1 ? 1.2 : 1.35
        if let body = sheepContainer?.childNodes.first {
            let retreat = SCNAction.group([
                .moveBy(x: 0, y: 0, z: -0.045 * emphasis, duration: 0.20),
                .rotateBy(x: -0.11 * emphasis, y: 0, z: 0, duration: 0.20)
            ])
            let stretch = SCNAction.group([
                .moveBy(x: 0, y: 0.015, z: 0.075 * emphasis, duration: 0.34),
                .rotateBy(x: 0.18 * emphasis, y: 0, z: 0, duration: 0.34)
            ])
            let settle = SCNAction.group([
                .moveBy(x: 0, y: -0.015, z: -0.030 * emphasis, duration: 0.30),
                .rotateBy(x: -0.07 * emphasis, y: 0, z: 0, duration: 0.30)
            ])
            body.runAction(
                .sequence([retreat, stretch, settle]),
                forKey: "handOfferBody"
            )
        }
        if let curiousNode, let curiousNodeBaseTransform {
            curiousNode.removeAction(forKey: "curiousLook")
            curiousNode.transform = curiousNodeBaseTransform
            curiousNode.runAction(
                .sequence([
                    .rotateBy(x: 0.16, y: 0, z: 0, duration: 0.18),
                    .wait(duration: 0.16),
                    .rotateBy(x: -0.16, y: 0, z: 0, duration: 0.22)
                ]),
                forKey: "handHintLook"
            )
        }
        let reach = SCNAction.group([
            .moveBy(x: 0, y: 0.11 * emphasis, z: 0.16 * emphasis, duration: 0.34),
            .rotateBy(x: -0.46 * emphasis, y: 0, z: -0.10, duration: 0.34)
        ])
        let returnToRest = SCNAction.group([
            .moveBy(x: 0, y: -0.11 * emphasis, z: -0.16 * emphasis, duration: 0.32),
            .rotateBy(x: 0.46 * emphasis, y: 0, z: 0.10, duration: 0.32)
        ])
        paw.runAction(
            .sequence([reach, .wait(duration: 0.45), returnToRest]),
            forKey: "handHintReach"
        ) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isHandTrainingActiveRequested,
                      self.openPalmFrameCount == 0 else { return }
                self.startHandInvitation()
            }
        }
        if level == 2 {
            showHandInvitationSparkle(near: paw)
        }
    }
    func showHandInvitationSparkle(near paw: SCNNode) {
        guard let sceneView else { return }
        for index in 0..<3 {
            let geometry = SCNSphere(radius: 0.006)
            geometry.firstMaterial?.diffuse.contents = UIColor.systemOrange
            geometry.firstMaterial?.lightingModel = .constant
            let spark = SCNNode(geometry: geometry)
            spark.simdWorldPosition = paw.presentation.simdWorldPosition
            sceneView.scene.rootNode.addChildNode(spark)
            let offset = CGFloat(index - 1) * 0.025
            spark.runAction(.sequence([
                .group([
                    .moveBy(x: offset, y: 0.045, z: 0, duration: 0.38),
                    .fadeOut(duration: 0.38)
                ]),
                .removeFromParentNode()
            ]))
        }
    }
    func lookTowardDetectedHand(at point: CGPoint) {
        guard !isHandSniffing else { return }
        guard let curiousNode, let curiousNodeBaseTransform else { return }
        curiousNode.removeAction(forKey: "handHintLook")
        if let paw = offeredPawNode,
           paw.action(forKey: "handInvite") != nil {
            paw.removeAction(forKey: "handInvite")
            if let offeredPawBaseTransform {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.18
                paw.transform = offeredPawBaseTransform
                SCNTransaction.commit()
            }
        }
        curiousNode.removeAction(forKey: "curiousLook")
        curiousNode.transform = curiousNodeBaseTransform

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.16
        curiousNode.eulerAngles.y += Float((0.5 - point.x) * 0.70)
        curiousNode.eulerAngles.x += Float((point.y - 0.5) * 0.32)
        SCNTransaction.commit()

        guard let model = sheepContainer?.childNodes.first else { return }
        for (name, direction) in [("Ear_L", 1.0), ("Ear_R", -1.0)] {
            let ear = model.childNode(withName: name, recursively: true)
            guard ear?.action(forKey: "handAlertEar") == nil else { continue }
            ear?.runAction(
                .sequence([
                    .rotateBy(x: 0, y: 0, z: 0.20 * direction, duration: 0.12),
                    .rotateBy(x: 0, y: 0, z: -0.20 * direction, duration: 0.16)
                ]),
                forKey: "handAlertEar"
            )
        }
    }
    func startHandSniff(near handPoint: CGPoint) {
        guard isHandTrainingActiveRequested,
              !isHandSniffing,
              !hasSniffedCurrentHand,
              !didCompleteHandGesture,
              let sceneView,
              let model = sheepContainer?.childNodes.first else { return }

        let headPosition = curiousNode?.presentation.worldPosition
            ?? model.presentation.worldPosition
        let projectedHead = sceneView.projectPoint(headPosition)
        let handScreenPoint = CGPoint(
            x: handPoint.x * sceneView.bounds.width,
            y: (1 - handPoint.y) * sceneView.bounds.height
        )
        guard projectedHead.z > 0,
              projectedHead.z < 1,
              hypot(
                handScreenPoint.x - CGFloat(projectedHead.x),
                handScreenPoint.y - CGFloat(projectedHead.y)
              ) < 280 else { return }

        isHandSniffing = true
        hasSniffedCurrentHand = true
        let visibleModelTransform = model.presentation.transform
        let visibleHeadTransform = curiousNode?.presentation.transform
        model.removeAction(forKey: "handOfferBody")
        curiousNode?.removeAction(forKey: "curiousLook")
        curiousNode?.removeAction(forKey: "handHintLook")
        model.transform = visibleModelTransform
        if let curiousNode, let visibleHeadTransform {
            curiousNode.transform = visibleHeadTransform
        }
        sniffModelStartTransform = visibleModelTransform
        sniffHeadStartTransform = visibleHeadTransform
        setWalking(true)
        onHandSniffStarted?()

        let direction: CGFloat = handScreenPoint.x >= CGFloat(projectedHead.x)
            ? 1 : -1
        let approachSide = SCNAction.group([
            .moveBy(x: 0.085 * direction, y: 0.008, z: 0.025, duration: 0.25),
            .rotateBy(x: 0, y: -0.12 * direction, z: 0, duration: 0.25)
        ])
        let inspectOtherSide = SCNAction.group([
            .moveBy(x: -0.17 * direction, y: -0.008, z: 0, duration: 0.40),
            .rotateBy(x: 0, y: 0.24 * direction, z: 0, duration: 0.40)
        ])
        let returnToCenter = SCNAction.group([
            .moveBy(x: 0.085 * direction, y: 0, z: -0.025, duration: 0.24),
            .rotateBy(x: 0, y: -0.12 * direction, z: 0, duration: 0.24)
        ])
        let sniffMotion = SCNAction.sequence([
            approachSide,
            .wait(duration: 0.06),
            inspectOtherSide,
            .wait(duration: 0.06),
            returnToCenter
        ])
        sniffMotion.timingMode = .easeInEaseOut

        if let curiousNode {
            curiousNode.runAction(
                .sequence([
                    .group([
                        .moveBy(x: 0, y: -0.025, z: 0.035, duration: 0.22),
                        .rotateBy(x: 0.14, y: 0, z: 0, duration: 0.22)
                    ]),
                    .wait(duration: 0.50),
                    .group([
                        .moveBy(x: 0, y: 0.025, z: -0.035, duration: 0.24),
                        .rotateBy(x: -0.14, y: 0, z: 0, duration: 0.24)
                    ])
                ]),
                forKey: "handSniffHead",
                completionHandler: {}
            )
        }

        handSniffTask?.cancel()
        handSniffTask = Task { @MainActor [weak self] in
            await model.runAction(sniffMotion, forKey: "handSniffBody")
            guard !Task.isCancelled, let self else { return }
            isHandSniffing = false
            handSniffTask = nil
            sniffModelStartTransform = nil
            sniffHeadStartTransform = nil
            setWalking(false)
            if openPalmFrameCount >= 3,
               let latestOpenPalmPoint,
               Date().timeIntervalSince(latestOpenPalmDate) < 0.55 {
                isFollowingHand = true
                handFollowReadyAt = Date().addingTimeInterval(0.70)
                lookTowardDetectedHand(at: latestOpenPalmPoint)
                followTrainingHand(at: latestOpenPalmPoint)
            }
        }
    }
    func stopHandSniff() {
        handSniffTask?.cancel()
        handSniffTask = nil
        guard isHandSniffing else { return }
        isHandSniffing = false
        if let model = sheepContainer?.childNodes.first {
            model.removeAction(forKey: "handSniffBody")
            if let sniffModelStartTransform {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.15
                model.transform = sniffModelStartTransform
                SCNTransaction.commit()
            }
        }
        curiousNode?.removeAction(forKey: "handSniffHead")
        if let curiousNode, let sniffHeadStartTransform {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.15
            curiousNode.transform = sniffHeadStartTransform
            SCNTransaction.commit()
        }
        sniffModelStartTransform = nil
        sniffHeadStartTransform = nil
        setWalking(false)
    }
    func followTrainingHand(at handPoint: CGPoint) {
        guard isFollowingHand,
              !isHandSniffing,
              !didCompleteHandGesture,
              let sceneView,
              let sheepContainer,
              let frame = sceneView.session.currentFrame,
              let planeIdentifier = placementPlaneIdentifier,
              let plane = frame.anchors.first(where: {
                  $0.identifier == planeIdentifier
              }) as? ARPlaneAnchor else { return }
        let now = Date()
        guard now.timeIntervalSince(lastHandFollowUpdate) > 0.48 else { return }

        let screenPoint = CGPoint(
            x: handPoint.x * sceneView.bounds.width,
            y: (1 - handPoint.y) * sceneView.bounds.height
        )
        let projectedHead = sceneView.projectPoint(
            curiousNode?.presentation.worldPosition
                ?? sheepContainer.presentation.worldPosition
        )
        guard projectedHead.z > 0, projectedHead.z < 1 else { return }

        // Hand pose has no reliable depth. Project its screen position onto
        // the detected floor, then keep the sheep inside that plane.
        let inferredPoint = sceneView.unprojectPoint(SCNVector3(
            Float(screenPoint.x),
            Float(screenPoint.y),
            projectedHead.z
        ))
        var targetWorld = SIMD4<Float>(
            inferredPoint.x, inferredPoint.y, inferredPoint.z, 1
        )
        if let query = sceneView.raycastQuery(
            from: screenPoint,
            allowing: .existingPlaneInfinite,
            alignment: .horizontal
        ), let hit = sceneView.session.raycast(query).first(where: {
            $0.anchor?.identifier == planeIdentifier
        }) {
            targetWorld = hit.worldTransform.columns.3
        }

        let targetLocal = simd_mul(simd_inverse(plane.transform), targetWorld)
        let margin: Float = 0.12
        let halfWidth = max(0, plane.extent.x * 0.5 - margin)
        let halfDepth = max(0, plane.extent.z * 0.5 - margin)
        guard halfWidth > 0.02, halfDepth > 0.02 else { return }
        let clampedLocal = SIMD4<Float>(
            min(max(targetLocal.x, plane.center.x - halfWidth),
                plane.center.x + halfWidth),
            plane.center.y,
            min(max(targetLocal.z, plane.center.z - halfDepth),
                plane.center.z + halfDepth),
            1
        )
        let target = simd_mul(plane.transform, clampedLocal)
        guard horizontalDistance(target, frame.camera.transform.columns.3) < 2 else {
            return
        }

        let current = sheepContainer.presentation.simdPosition
        let horizontalDelta = SIMD3<Float>(
            target.x - current.x, 0, target.z - current.z
        )
        let distance = simd_length(horizontalDelta)
        guard distance > 0.19 else {
            if isHandFollowMoving {
                haltHandFollowMovement()
            }
            return
        }

        let targetPosition = SIMD3<Float>(target.x, target.y, target.z)
        guard !isHandFollowMoving || lastHandFollowTarget.map({
                  simd_distance($0, targetPosition) > 0.13
              }) == true else { return }

        let travel = min(distance - 0.16, 0.38)
        let destination = current + (horizontalDelta / distance) * travel
        let position = SIMD4<Float>(
            destination.x, target.y, destination.z, 1
        )
        lastHandFollowUpdate = now
        lastHandFollowTarget = targetPosition
        isHandFollowMoving = true
        handFollowMoveID &+= 1
        let moveID = handFollowMoveID
        setWalking(true)
        walkSheep(
            to: uprightFacingTransform(
                position: position,
                cameraPosition: target
            ),
            duration: max(0.65, min(1.25, TimeInterval(travel / 0.32)))
        ) { [weak self] in
            guard let self, handFollowMoveID == moveID else { return }
            isHandFollowMoving = false
            lastHandFollowTarget = nil
            setWalking(false)
        }
    }
    func haltHandFollowMovement() {
        handFollowMoveID &+= 1
        isHandFollowMoving = false
        lastHandFollowTarget = nil
        if let sheepContainer,
           sheepContainer.action(forKey: "spatialMove") != nil {
            let visibleTransform = sheepContainer.presentation.simdTransform
            sheepContainer.removeAction(forKey: "spatialMove")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            sheepContainer.simdTransform = visibleTransform
            SCNTransaction.commit()
        }
        setWalking(false)
    }
    func stopFollowingHand() {
        isFollowingHand = false
        handFollowReadyAt = .distantPast
        lastHandFollowUpdate = .distantPast
        haltHandFollowMovement()
    }
    func scheduleHandPawAttempt(near handPoint: CGPoint) {
        guard
            handPawAttemptTask == nil,
            !didCompleteHandGesture,
            !isHandSniffing,
            (!isHandTrainingActiveRequested || (
                hasSniffedCurrentHand
                && Date() >= handFollowReadyAt
                && !isHandFollowMoving
            )),
            (lastAppliedHandTrackingPoint != nil || isEverydayInvitationActive),
            let sceneView,
            let paw = offeredPawNode
        else { return }

        let projectedPaw = sceneView.projectPoint(
            paw.presentation.worldPosition
        )
        let handScreenPoint = CGPoint(
            x: handPoint.x * sceneView.bounds.width,
            y: (1 - handPoint.y) * sceneView.bounds.height
        )
        guard projectedPaw.z > 0,
              hypot(
                handScreenPoint.x - CGFloat(projectedPaw.x),
                handScreenPoint.y - CGFloat(projectedPaw.y)
              ) < 240 else { return }

        handPawAttemptTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let hesitation = isEverydayInvitationActive
                ? 0.45
                : max(0.45, 1.45 - Double(handTrainingRound) * 0.40
                    - Double(handTrainingSkill) * 0.08)
            try? await Task.sleep(for: .seconds(hesitation))
            guard !Task.isCancelled,
                  openPalmFrameCount >= 3,
                  !isHandFollowMoving,
                  (isHandTrainingActiveRequested || isEverydayInvitationActive),
                  let paw = offeredPawNode else {
                handPawAttemptTask = nil
                return
            }

            stopFollowingHand()
            playCuriousLook()
            let reach = CGFloat(0.13 + Double(handTrainingSkill) * 0.014)
            await paw.runAction(
                .group([
                    .moveBy(x: 0, y: 0.09, z: reach, duration: 0.45),
                    .rotateBy(x: -0.52, y: 0, z: -0.12, duration: 0.45)
                ]),
                forKey: "handOffer"
            )
            guard !Task.isCancelled else { return }
            guard let latestOpenPalmPoint,
                  Date().timeIntervalSince(latestOpenPalmDate) < 0.55 else {
                retractHandPawAttempt()
                startHandInvitation()
                return
            }
            let pawScreenPoint = sceneView.projectPoint(
                paw.presentation.worldPosition
            )
            let palmScreenPoint = CGPoint(
                x: latestOpenPalmPoint.x * sceneView.bounds.width,
                y: (1 - latestOpenPalmPoint.y) * sceneView.bounds.height
            )
            guard pawScreenPoint.z > 0,
                  hypot(
                    palmScreenPoint.x - CGFloat(pawScreenPoint.x),
                    palmScreenPoint.y - CGFloat(pawScreenPoint.y)
                  ) < max(120, sceneView.bounds.width * 0.43) else {
                retractHandPawAttempt()
                startHandInvitation()
                return
            }

            didCompleteHandGesture = true
            if isEverydayInvitationActive {
                onEverydayHandContact?()
                playHandHighFive()
                return
            }
            onHandGestureCompleted?()

            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            retractHandPawAttempt()
        }
    }
    func retractHandPawAttempt() {
        handPawAttemptTask?.cancel()
        handPawAttemptTask = nil
        didCompleteHandGesture = false
        if let paw = offeredPawNode,
           let offeredPawBaseTransform {
            paw.removeAction(forKey: "handOffer")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.28
            paw.transform = offeredPawBaseTransform
            SCNTransaction.commit()
        }
        onHandPawRetracted?()
    }
    func playHandCommandPaw() {
        stopHandTrainingSnackPoking(animated: false)
        guard let sheepContainer,
              let model = sheepContainer.childNodes.first,
              let paw = model.childNode(withName: "Arm_R", recursively: true)
                ?? model.childNode(withName: "Foot_R", recursively: true) else { return }
        isHandCommandFocusMoving = false
        stopRoaming()
        setWalking(false)

        if let frame = sceneView?.session.currentFrame {
            let position = sheepContainer.presentation.simdWorldPosition
            let camera = frame.camera.transform.columns.3
            let yaw = atan2(camera.x - position.x, camera.z - position.z)
            sheepContainer.runAction(
                .rotateTo(
                    x: 0, y: CGFloat(yaw), z: 0,
                    duration: 0.18, usesShortestUnitArc: true
                ),
                forKey: "handCommandFacing"
            )
        }

        let restingTransform = paw.presentation.transform
        paw.removeAction(forKey: "handCommandPaw")
        paw.transform = restingTransform
        // The rig has no elbow to bridge a displaced paw back to its shoulder.
        // Swing it forward while keeping the joint inside the wool silhouette.
        let pawInward: CGFloat = isYangpakaModel ? -0.07 : -0.08
        let pawLift: CGFloat = isYangpakaModel ? 0.03 : 0.12
        let pawReach: CGFloat = isYangpakaModel ? 0.14 : 0.14
        let lift = SCNAction.group([
            .moveBy(x: pawInward, y: pawLift, z: pawReach, duration: 0.34),
            .rotateBy(x: -0.78, y: 0, z: -0.72, duration: 0.34)
        ])
        lift.timingMode = .easeOut
        let beckon = SCNAction.sequence([
            .rotateBy(x: 0, y: 0, z: -0.10, duration: 0.13),
            .rotateBy(x: 0, y: 0, z: 0.10, duration: 0.13)
        ])
        let lower = SCNAction.group([
            .moveBy(x: -pawInward, y: -pawLift, z: -pawReach, duration: 0.30),
            .rotateBy(x: 0.78, y: 0, z: 0.72, duration: 0.30)
        ])
        lower.timingMode = .easeInEaseOut
        paw.runAction(
            .sequence([lift, .wait(duration: 0.16), beckon, .wait(duration: 0.45), lower]),
            forKey: "handCommandPaw"
        )
        if let visiblePaw = visibleTrainingPaw(side: 1) {
            visiblePaw.removeAllActions()
            visiblePaw.eulerAngles = SCNVector3Zero
            visiblePaw.runAction(
                .sequence([
                    .fadeIn(duration: 0.25),
                    .wait(duration: 0.98),
                    .fadeOut(duration: 0.28)
                ]),
                forKey: "visibleHandCommandPaw"
            )
        }

        curiousNode?.runAction(
            .sequence([
                .rotateBy(x: 0.12, y: 0.10, z: 0, duration: 0.22),
                .wait(duration: 0.38),
                .rotateBy(x: -0.12, y: -0.10, z: 0, duration: 0.28)
            ]),
            forKey: "handCommandLook",
            completionHandler: {}
        )
    }
    func playHandHighFive() {
        guard let paw = offeredPawNode else { return }
        stopHandSniff()
        stopFollowingHand()
        handPawAttemptTask?.cancel()
        handPawAttemptTask = nil
        if isHandTrainingActiveRequested {
            setHandTrackingEnabled(false)
        }
        paw.removeAction(forKey: "handOffer")

        let tap = SCNAction.sequence([
            .group([
                .moveBy(x: 0, y: 0.08, z: 0.20, duration: 0.16),
                .rotateBy(x: -0.28, y: 0, z: 0, duration: 0.16)
            ]),
            .moveBy(x: 0, y: -0.04, z: -0.08, duration: 0.18)
        ])
        paw.runAction(tap, forKey: "handHighFive")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            guard let self, let paw = offeredPawNode else { return }
            if let sceneView, let latestOpenPalmPoint {
                let pawDepth = sceneView.projectPoint(
                    paw.presentation.worldPosition
                ).z
                let contactPoint = sceneView.unprojectPoint(SCNVector3(
                    Float(latestOpenPalmPoint.x * sceneView.bounds.width),
                    Float((1 - latestOpenPalmPoint.y) * sceneView.bounds.height),
                    pawDepth
                ))
                showHandContactBurst(at: SIMD3<Float>(
                    contactPoint.x,
                    contactPoint.y,
                    contactPoint.z
                ))
            } else {
                showHandContactBurst(at: paw.presentation.simdWorldPosition)
            }
        }
        playHandTrainingNibble()
        if handTrainingRound == 2 && isHandTrainingActiveRequested {
            playSnackHappiness()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard let self,
                  (isHandTrainingActiveRequested || isEverydayInvitationActive),
                  let paw = offeredPawNode,
                  let offeredPawBaseTransform else { return }
            paw.removeAction(forKey: "handHighFive")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.3
            paw.transform = offeredPawBaseTransform
            SCNTransaction.commit()
            didCompleteHandGesture = false
            if isEverydayInvitationActive {
                endEverydayHandInvitationIfNeeded()
            }
        }
    }
    func playHandTrainingNibble() {
        guard let head = curiousNode else { return }
        head.removeAction(forKey: "curiousLook")
        let dip = SCNAction.moveBy(
            x: 0,
            y: -0.035,
            z: 0.04,
            duration: 0.18
        )
        let nibble = SCNAction.repeat(
            .sequence([
                .moveBy(x: 0, y: -0.012, z: 0, duration: 0.10),
                .moveBy(x: 0, y: 0.012, z: 0, duration: 0.10)
            ]),
            count: 3
        )
        let rise = SCNAction.moveBy(
            x: 0,
            y: 0.035,
            z: -0.04,
            duration: 0.22
        )
        head.runAction(
            .sequence([dip, nibble, rise]),
            forKey: "handTrainingNibble"
        )
    }
    func showHandContactBurst(at position: SIMD3<Float>) {
        guard let sceneView else { return }

        for index in 0..<3 {
            let ring = SCNNode(
                geometry: SCNTorus(
                    ringRadius: 0.032 + (CGFloat(index) * 0.012),
                    pipeRadius: 0.005
                )
            )
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.white
            material.emission.contents = UIColor.systemOrange
            material.lightingModel = .constant
            ring.geometry?.materials = [material]
            ring.simdWorldPosition = position
            ring.constraints = [SCNBillboardConstraint()]
            ring.scale = SCNVector3(0.25, 0.25, 0.25)
            sceneView.scene.rootNode.addChildNode(ring)

            let delay = SCNAction.wait(duration: Double(index) * 0.06)
            let burst = SCNAction.group([
                .scale(to: 2.8 + CGFloat(index) * 0.4, duration: 0.48),
                .fadeOut(duration: 0.48)
            ])
            burst.timingMode = .easeOut
            ring.runAction(.sequence([delay, burst, .removeFromParentNode()]))
        }
    }
    func resetHandTrainingPose() {
        stopHandSniff()
        stopFollowingHand()
        handPawAttemptTask?.cancel()
        handPawAttemptTask = nil
        setHandTrackingEnabled(
            isHandTrackingRequestedByUI
                || isPettingDetectionEnabledRequested
                || isAwaitingCallFallRescue
        )
        lastAppliedHandTrackingPoint = nil
        resetCuriousNode()
        guard let offeredPawNode, let offeredPawBaseTransform else { return }
        offeredPawNode.removeAction(forKey: "handOffer")
        offeredPawNode.removeAction(forKey: "handInvite")
        offeredPawNode.removeAction(forKey: "handHighFive")
        offeredPawNode.removeAction(forKey: "handReachTowardUser")
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.25
        offeredPawNode.transform = offeredPawBaseTransform
        SCNTransaction.commit()
        if let model = sheepContainer?.childNodes.first,
           let modelBaseTransform {
            model.removeAction(forKey: "handOfferBody")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.25
            model.transform = modelBaseTransform
            SCNTransaction.commit()
        }
    }
}
