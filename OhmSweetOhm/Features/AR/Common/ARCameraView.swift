import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

private final class SendablePixelBuffer: @unchecked Sendable {
    let value: CVPixelBuffer

    init(_ value: CVPixelBuffer) {
        self.value = value
    }
}

struct ARCameraView: UIViewRepresentable {
    let isSheepVisible: Bool
    let isSheepWalking: Bool
    let isSheepCloseUp: Bool
    let isSheepEating: Bool
    let sheepCallRequestID: Int
    let isWalkModeActive: Bool
    let discoveredMaterial: OSOWalkMaterial?
    let discoveryEventID: Int
    let walkSnackFeedEventID: Int
    let isTrainingMenuPresented: Bool
    let isHandTrainingActive: Bool
    let isHandTrackingEnabled: Bool
    let handTrainingRequestID: Int
    let handHighFiveRequestID: Int
    let handTrackingPoint: CGPoint?
    let onHandPresenceChanged: (Bool, CGPoint?) -> Void
    let onHandGestureCompleted: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARSCNView {
        let sceneView = ARSCNView(frame: .zero)
        sceneView.scene = SCNScene()
        sceneView.automaticallyUpdatesLighting = true
        sceneView.autoenablesDefaultLighting = true
        sceneView.backgroundColor = .black

        context.coordinator.attach(to: sceneView)
        context.coordinator.update(
            isVisible: isSheepVisible,
            isWalking: isSheepWalking,
            isCloseUp: isSheepCloseUp,
            isEating: isSheepEating,
            callRequestID: sheepCallRequestID,
            isWalkModeActive: isWalkModeActive,
            discoveredMaterial: discoveredMaterial,
            discoveryEventID: discoveryEventID,
            walkSnackFeedEventID: walkSnackFeedEventID,
            isTrainingMenuPresented: isTrainingMenuPresented,
            isHandTrainingActive: isHandTrainingActive,
            isHandTrackingEnabled: isHandTrackingEnabled,
            handTrainingRequestID: handTrainingRequestID,
            handHighFiveRequestID: handHighFiveRequestID,
            handTrackingPoint: handTrackingPoint,
            onHandPresenceChanged: onHandPresenceChanged,
            onHandGestureCompleted: onHandGestureCompleted
        )

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.environmentTexturing = .automatic
        sceneView.session.run(
            configuration,
            options: [.resetTracking, .removeExistingAnchors]
        )
        context.coordinator.loadSheep()
        return sceneView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.update(
            isVisible: isSheepVisible,
            isWalking: isSheepWalking,
            isCloseUp: isSheepCloseUp,
            isEating: isSheepEating,
            callRequestID: sheepCallRequestID,
            isWalkModeActive: isWalkModeActive,
            discoveredMaterial: discoveredMaterial,
            discoveryEventID: discoveryEventID,
            walkSnackFeedEventID: walkSnackFeedEventID,
            isTrainingMenuPresented: isTrainingMenuPresented,
            isHandTrainingActive: isHandTrainingActive,
            isHandTrackingEnabled: isHandTrackingEnabled,
            handTrainingRequestID: handTrainingRequestID,
            handHighFiveRequestID: handHighFiveRequestID,
            handTrackingPoint: handTrackingPoint,
            onHandPresenceChanged: onHandPresenceChanged,
            onHandGestureCompleted: onHandGestureCompleted
        )
    }

    static func dismantleUIView(_ uiView: ARSCNView, coordinator: Coordinator) {
        coordinator.stop()
        uiView.session.pause()
    }

    @MainActor
    final class Coordinator {
        private weak var sceneView: ARSCNView?
        private var placementTask: Task<Void, Never>?
        private var roamingTask: Task<Void, Never>?
        private var discoveryTask: Task<Void, Never>?
        private var walkFeedingTask: Task<Void, Never>?
        private var trainingWaitTask: Task<Void, Never>?
        private var handTrackingTask: Task<Void, Never>?
        private let handDetectionQueue = DispatchQueue(
            label: "com.ohmsweetohm.hand-pose",
            qos: .userInitiated
        )
        private var sheepContainer: SCNNode?
        private weak var curiousNode: SCNNode?
        private var curiousNodeBaseTransform: SCNMatrix4?
        private var homeTransform: simd_float4x4?
        private var placementPlaneIdentifier: UUID?
        private var isPlaced = false
        private var isVisibleRequested = true
        private var isWalkingRequested = false
        private var isCloseUpRequested = false
        private var isEatingRequested = false
        private var isWalkModeActiveRequested = false
        private var isTrainingMenuPresentedRequested = false
        private var isWaitingAtTrainingMenu = false
        private var isHandTrainingActiveRequested = false
        private var isHandTrackingEnabledRequested = false
        private var isHandDetectionInFlight = false
        private var handMissingFrameCount = 0
        private var openPalmFrameCount = 0
        private var didCompleteHandGesture = false
        private var didExtendPawTowardHand = false
        private var lastAppliedHandTrackingPoint: CGPoint?
        private var isRoamingWalking = false
        private var appliedCloseUp: Bool?
        private var appliedEating: Bool?
        private var appliedCallRequestID = 0
        private var appliedHandTrainingRequestID = 0
        private var appliedHandHighFiveRequestID = 0
        private var appliedDiscoveryEventID = 0
        private var appliedWalkSnackFeedEventID = 0
        private var pendingWalkSnackFeed = false
        private var pendingDiscoveredMaterial: OSOWalkMaterial?
        private var walkActions: [String: SCNAction] = [:]
        private var modelBaseTransform: SCNMatrix4?
        private var heldMaterialNode: SCNNode?
        private weak var offeredPawNode: SCNNode?
        private var offeredPawBaseTransform: SCNMatrix4?
        private var onHandPresenceChanged: ((Bool, CGPoint?) -> Void)?
        private var onHandGestureCompleted: (() -> Void)?

        func attach(to sceneView: ARSCNView) {
            self.sceneView = sceneView
        }

        func loadSheep() {
            guard
                sheepContainer == nil,
                let sceneView,
                let url = Bundle.main.url(
                    forResource: "Sheep",
                    withExtension: "usdz"
                )
            else { return }

            guard let referenceNode = SCNReferenceNode(url: url) else { return }
            referenceNode.load()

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

        func update(
            isVisible: Bool,
            isWalking: Bool,
            isCloseUp: Bool,
            isEating: Bool,
            callRequestID: Int,
            isWalkModeActive: Bool,
            discoveredMaterial: OSOWalkMaterial?,
            discoveryEventID: Int,
            walkSnackFeedEventID: Int,
            isTrainingMenuPresented: Bool,
            isHandTrainingActive: Bool,
            isHandTrackingEnabled: Bool,
            handTrainingRequestID: Int,
            handHighFiveRequestID: Int,
            handTrackingPoint: CGPoint?,
            onHandPresenceChanged: @escaping (Bool, CGPoint?) -> Void,
            onHandGestureCompleted: @escaping () -> Void
        ) {
            let walkModeChanged = isWalkModeActiveRequested != isWalkModeActive
            let trainingMenuChanged = isTrainingMenuPresentedRequested
                != isTrainingMenuPresented
            let handTrainingChanged = isHandTrainingActiveRequested
                != isHandTrainingActive
            let receivedHandTrainingRequest = appliedHandTrainingRequestID
                != handTrainingRequestID
            let receivedHighFiveRequest = appliedHandHighFiveRequestID
                != handHighFiveRequestID
            let receivedNewCall = appliedCallRequestID != callRequestID
            appliedCallRequestID = callRequestID
            appliedHandTrainingRequestID = handTrainingRequestID
            appliedHandHighFiveRequestID = handHighFiveRequestID
            self.onHandPresenceChanged = onHandPresenceChanged
            self.onHandGestureCompleted = onHandGestureCompleted
            isVisibleRequested = isVisible
            isWalkingRequested = isWalking
            isCloseUpRequested = isCloseUp
            isEatingRequested = isEating
            isWalkModeActiveRequested = isWalkModeActive
            isTrainingMenuPresentedRequested = isTrainingMenuPresented
            isHandTrainingActiveRequested = isHandTrainingActive
            sheepContainer?.isHidden = !isVisible || !isPlaced
            setEating(isEating)
            setHandTrackingEnabled(isHandTrackingEnabled)

            if isHandTrainingActive {
                stopRoaming()
            } else if handTrainingChanged {
                resetHandTrainingPose()
                if isPlaced, !isCloseUp, !isEating, isVisible {
                    scheduleRoamingIfNeeded()
                }
            } else if isTrainingMenuPresented {
                stopRoaming()
                if isPlaced,
                   trainingMenuChanged || (!isWaitingAtTrainingMenu && trainingWaitTask == nil) {
                    moveSheepToTrainingWaitPosition()
                }
            } else if trainingMenuChanged {
                stopTrainingWait()
                stopRoaming()
                if isPlaced,
                   !isCloseUp,
                   !isEating,
                   isVisible,
                   !receivedNewCall {
                    scheduleRoamingIfNeeded()
                }
            } else if isCloseUp || isEating || !isVisible || receivedNewCall {
                stopRoaming()
            } else if isPlaced {
                scheduleRoamingIfNeeded()
            }
            setWalking(isWalkingRequested || isRoamingWalking)

            if receivedHandTrainingRequest, isPlaced {
                presentHandOffer()
            }
            if handTrackingPoint != lastAppliedHandTrackingPoint {
                lastAppliedHandTrackingPoint = handTrackingPoint
                if let handTrackingPoint, isHandTrainingActive {
                    lookTowardDetectedHand(at: handTrackingPoint)
                }
            }
            if receivedHighFiveRequest, isPlaced {
                playHandHighFive()
            }

            if walkModeChanged, !isWalkModeActive {
                stopDiscoveryPresentation()
                stopWalkFeeding()
            }

            if appliedWalkSnackFeedEventID != walkSnackFeedEventID {
                appliedWalkSnackFeedEventID = walkSnackFeedEventID
                pendingWalkSnackFeed = true
                if isPlaced, isWalkModeActive {
                    pendingWalkSnackFeed = false
                    presentWalkSnackFeeding()
                    return
                }
            }

            if appliedDiscoveryEventID != discoveryEventID {
                appliedDiscoveryEventID = discoveryEventID
                pendingDiscoveredMaterial = discoveredMaterial
                if let discoveredMaterial, isPlaced, isWalkModeActive {
                    pendingDiscoveredMaterial = nil
                    presentDiscovery(discoveredMaterial)
                    return
                }
            }

            if receivedNewCall, isPlaced {
                appliedCloseUp = true
                moveSheep(isCloseUp: true)
                return
            }

            guard isPlaced, appliedCloseUp != isCloseUp else { return }
            appliedCloseUp = isCloseUp
            moveSheep(isCloseUp: isCloseUp)
        }

        func stop() {
            placementTask?.cancel()
            roamingTask?.cancel()
            discoveryTask?.cancel()
            walkFeedingTask?.cancel()
            trainingWaitTask?.cancel()
            handTrackingTask?.cancel()
            heldMaterialNode?.removeFromParentNode()
            sheepContainer?.removeAllActions()
            sheepContainer?.removeFromParentNode()
        }

        private func schedulePlacement() {
            placementTask?.cancel()
            placementTask = Task { @MainActor [weak self] in
                guard let self else { return }

                while !Task.isCancelled {
                    guard !Task.isCancelled else { return }
                    if placeSheepOnDetectedPlane() {
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }

        private func placeSheepOnDetectedPlane() -> Bool {
            guard
                let sceneView,
                let sheepContainer,
                let frame = sceneView.session.currentFrame,
                let plane = detectedHorizontalPlane(in: frame)
            else { return false }

            let localCenter = SIMD4<Float>(
                plane.center.x,
                plane.center.y,
                plane.center.z,
                1
            )
            let worldCenter = simd_mul(plane.transform, localCenter)
            let cameraPosition = frame.camera.transform.columns.3
            let directionX = cameraPosition.x - worldCenter.x
            let directionZ = cameraPosition.z - worldCenter.z
            let yaw = atan2(directionX, directionZ)

            var transform = matrix_identity_float4x4
            let cosine = cos(yaw)
            let sine = sin(yaw)
            transform.columns.0 = SIMD4(cosine, 0, -sine, 0)
            transform.columns.1 = SIMD4(0, 1, 0, 0)
            transform.columns.2 = SIMD4(sine, 0, cosine, 0)
            transform.columns.3 = SIMD4(
                worldCenter.x,
                worldCenter.y,
                worldCenter.z,
                1
            )

            sheepContainer.simdTransform = transform
            placementPlaneIdentifier = plane.identifier
            finishPlacement(with: transform)
            return true
        }

        private func detectedHorizontalPlane(in frame: ARFrame) -> ARPlaneAnchor? {
            let planes = frame.anchors.compactMap { anchor -> ARPlaneAnchor? in
                guard
                    let plane = anchor as? ARPlaneAnchor,
                    plane.alignment == .horizontal,
                    plane.extent.x >= 0.25,
                    plane.extent.z >= 0.25
                else { return nil }
                return plane
            }

            if let floor = planes.first(where: { $0.classification == .floor }) {
                return floor
            }

            return planes.max {
                ($0.extent.x * $0.extent.z) < ($1.extent.x * $1.extent.z)
            }
        }

        private func finishPlacement(with transform: simd_float4x4) {
            homeTransform = transform
            isPlaced = true
            appliedCloseUp = false
            sheepContainer?.isHidden = !isVisibleRequested

            if isCloseUpRequested {
                appliedCloseUp = true
                moveSheep(isCloseUp: true)
            } else if isWalkModeActiveRequested, pendingWalkSnackFeed {
                pendingWalkSnackFeed = false
                presentWalkSnackFeeding()
            } else if isWalkModeActiveRequested,
                      let pendingDiscoveredMaterial {
                self.pendingDiscoveredMaterial = nil
                presentDiscovery(pendingDiscoveredMaterial)
            } else if isHandTrainingActiveRequested {
                presentHandOffer()
            } else if isTrainingMenuPresentedRequested {
                moveSheepToTrainingWaitPosition()
            } else {
                scheduleRoamingIfNeeded()
            }
        }

        private func moveSheepToTrainingWaitPosition() {
            guard
                let sceneView,
                let sheepContainer,
                let frame = sceneView.session.currentFrame
            else { return }

            stopTrainingWait()
            stopRoaming()

            let waitPoint = CGPoint(
                x: sceneView.bounds.width * 0.34,
                y: sceneView.bounds.height * 0.52
            )
            let raycastTarget = sceneView.raycastQuery(
                from: waitPoint,
                allowing: .existingPlaneGeometry,
                alignment: .horizontal
            ).flatMap { query in
                sceneView.session.raycast(query).first(where: { result in
                    guard let placementPlaneIdentifier else { return true }
                    return result.anchor?.identifier == placementPlaneIdentifier
                })
            }

            let target: simd_float4x4
            if let raycastTarget {
                target = uprightFacingTransform(
                    position: raycastTarget.worldTransform.columns.3,
                    cameraPosition: frame.camera.transform.columns.3
                )
            } else if let homeTransform {
                target = uprightFacingTransform(
                    position: homeTransform.columns.3,
                    cameraPosition: frame.camera.transform.columns.3
                )
            } else {
                return
            }

            isWaitingAtTrainingMenu = false
            isRoamingWalking = true
            setWalking(true)
            let distance = simd_distance(
                sheepContainer.presentation.simdPosition,
                SIMD3<Float>(
                    target.columns.3.x,
                    target.columns.3.y,
                    target.columns.3.z
                )
            )
            let duration = min(3.0, max(1.4, TimeInterval(distance / 0.22)))
            walkSheep(to: target, duration: duration)

            trainingWaitTask = Task { @MainActor [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled,
                      isTrainingMenuPresentedRequested else { return }

                isRoamingWalking = false
                isWaitingAtTrainingMenu = true
                setWalking(isWalkingRequested)
                playCuriousLook()
                trainingWaitTask = nil
            }
        }

        private func stopTrainingWait() {
            trainingWaitTask?.cancel()
            trainingWaitTask = nil
            isWaitingAtTrainingMenu = false
            isRoamingWalking = false
            setWalking(isWalkingRequested)
        }

        private func setHandTrackingEnabled(_ isEnabled: Bool) {
            guard isHandTrackingEnabledRequested != isEnabled else { return }
            isHandTrackingEnabledRequested = isEnabled
            handTrackingTask?.cancel()
            handTrackingTask = nil
            handMissingFrameCount = 0
            openPalmFrameCount = 0

            guard isEnabled else { return }
            didCompleteHandGesture = false
            handTrackingTask = Task { @MainActor [weak self] in
                guard let self else { return }
                while !Task.isCancelled, isHandTrackingEnabledRequested {
                    requestHandDetectionIfPossible()
                    try? await Task.sleep(for: .milliseconds(180))
                }
            }
        }

        private func requestHandDetectionIfPossible() {
            guard
                !isHandDetectionInFlight,
                isHandTrackingEnabledRequested,
                let pixelBuffer = sceneView?.session.currentFrame?.capturedImage
            else { return }

            isHandDetectionInFlight = true
            let sendableBuffer = SendablePixelBuffer(pixelBuffer)
            handDetectionQueue.async { [weak self] in
                let result = Self.detectHand(in: sendableBuffer.value)
                DispatchQueue.main.async { [weak self] in
                    self?.handleHandDetection(result)
                }
            }
        }

        nonisolated private static func detectHand(
            in pixelBuffer: CVPixelBuffer
        ) -> (isPresent: Bool, isOpenPalm: Bool, point: CGPoint?) {
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 1
            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .right,
                options: [:]
            )
            guard
                (try? handler.perform([request])) != nil,
                let observation = request.results?.first,
                let wrist = try? observation.recognizedPoint(.wrist),
                wrist.confidence > 0.25
            else { return (false, false, nil) }

            let fingerPairs: [(VNHumanHandPoseObservation.JointName,
                               VNHumanHandPoseObservation.JointName)] = [
                (.indexTip, .indexPIP),
                (.middleTip, .middlePIP),
                (.ringTip, .ringPIP),
                (.littleTip, .littlePIP)
            ]
            var visiblePoints = [wrist.location]
            var extendedFingerCount = 0

            for (tipName, jointName) in fingerPairs {
                guard
                    let tip = try? observation.recognizedPoint(tipName),
                    let joint = try? observation.recognizedPoint(jointName),
                    tip.confidence > 0.25,
                    joint.confidence > 0.25
                else { continue }

                visiblePoints.append(tip.location)
                if distance(tip.location, wrist.location)
                    > distance(joint.location, wrist.location) * 1.18 {
                    extendedFingerCount += 1
                }
            }

            let average = visiblePoints.reduce(CGPoint.zero) { partial, point in
                CGPoint(x: partial.x + point.x, y: partial.y + point.y)
            }
            let point = CGPoint(
                x: average.x / CGFloat(visiblePoints.count),
                y: average.y / CGFloat(visiblePoints.count)
            )
            return (true, extendedFingerCount >= 3, point)
        }

        nonisolated private static func distance(
            _ lhs: CGPoint,
            _ rhs: CGPoint
        ) -> CGFloat {
            hypot(lhs.x - rhs.x, lhs.y - rhs.y)
        }

        private func handleHandDetection(
            _ result: (isPresent: Bool, isOpenPalm: Bool, point: CGPoint?)
        ) {
            isHandDetectionInFlight = false
            guard isHandTrackingEnabledRequested else { return }

            if result.isPresent {
                handMissingFrameCount = 0
                onHandPresenceChanged?(true, result.point)
                openPalmFrameCount = result.isOpenPalm
                    ? openPalmFrameCount + 1
                    : 0

                if openPalmFrameCount >= 3, !didCompleteHandGesture {
                    didCompleteHandGesture = true
                    onHandGestureCompleted?()
                }
            } else {
                openPalmFrameCount = 0
                handMissingFrameCount += 1
                if handMissingFrameCount == 3 {
                    onHandPresenceChanged?(false, nil)
                }
            }
        }

        private func presentHandOffer() {
            guard let model = sheepContainer?.childNodes.first else { return }
            stopTrainingWait()
            stopRoaming()
            setWalking(false)
            didCompleteHandGesture = false
            didExtendPawTowardHand = false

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

            let reach = SCNAction.group([
                .rotateBy(x: -0.95, y: 0, z: -0.16, duration: 0.48),
                .moveBy(x: 0, y: 0.08, z: 0.20, duration: 0.48)
            ])
            reach.timingMode = .easeInEaseOut
            let invite = SCNAction.sequence([
                .rotateBy(x: 0, y: 0, z: 0.08, duration: 0.22),
                .rotateBy(x: 0, y: 0, z: -0.08, duration: 0.22)
            ])
            paw.runAction(.sequence([reach, invite]), forKey: "handOffer")
            model.runAction(
                .group([
                    .moveBy(x: 0, y: 0.025, z: 0.10, duration: 0.48),
                    .rotateBy(x: -0.08, y: 0, z: 0, duration: 0.48)
                ]),
                forKey: "handOfferBody"
            )
            playCuriousLook()
        }

        private func lookTowardDetectedHand(at point: CGPoint) {
            guard let curiousNode, let curiousNodeBaseTransform else { return }
            curiousNode.removeAction(forKey: "curiousLook")
            curiousNode.transform = curiousNodeBaseTransform

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.16
            curiousNode.eulerAngles.y += Float((0.5 - point.x) * 0.70)
            curiousNode.eulerAngles.x += Float((point.y - 0.5) * 0.32)
            SCNTransaction.commit()

            guard let model = sheepContainer?.childNodes.first else { return }
            if !didExtendPawTowardHand, let offeredPawNode {
                didExtendPawTowardHand = true
                offeredPawNode.runAction(
                    .group([
                        .moveBy(x: 0, y: 0.045, z: 0.14, duration: 0.30),
                        .rotateBy(x: -0.22, y: 0, z: 0, duration: 0.30)
                    ]),
                    forKey: "handReachTowardUser"
                )
            }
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

        private func playHandHighFive() {
            guard let paw = offeredPawNode else { return }
            setHandTrackingEnabled(false)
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
                showHandContactBurst(at: paw.presentation.simdWorldPosition)
            }
            playSnackHappiness()
        }

        private func showHandContactBurst(at position: SIMD3<Float>) {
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

        private func resetHandTrainingPose() {
            setHandTrackingEnabled(false)
            lastAppliedHandTrackingPoint = nil
            resetCuriousNode()
            guard let offeredPawNode, let offeredPawBaseTransform else { return }
            offeredPawNode.removeAction(forKey: "handOffer")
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

        private func moveSheep(isCloseUp: Bool) {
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
            } else if let homeTransform {
                target = homeTransform
            } else {
                return
            }

            walkSheep(to: target, duration: 1.8)

            if !isCloseUp {
                isRoamingWalking = true
                setWalking(true)
                scheduleRoamingIfNeeded()
            }
        }

        private func scheduleRoamingIfNeeded() {
            guard roamingTask == nil,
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
                        let target = randomRoamingTarget(on: plane)
                    else {
                        try? await Task.sleep(for: .milliseconds(300))
                        continue
                    }

                    resetCuriousNode()
                    resetSearchBody()
                    isRoamingWalking = true
                    setWalking(true)

                    let moveDuration = isWalkModeActiveRequested
                        ? Double.random(in: 4.2...5.6)
                        : Double.random(in: 4.5...6.0)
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
                }

                isRoamingWalking = false
                setWalking(isWalkingRequested)
                roamingTask = nil
            }
        }

        private func presentDiscovery(_ material: OSOWalkMaterial) {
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

        private func presentWalkSnackFeeding() {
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

        private func stopWalkFeeding() {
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

        private func playWalkSnackEating() {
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

        private func playSnackHappiness() {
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

        private func stopDiscoveryPresentation() {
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

        private func showHeldMaterial(_ material: OSOWalkMaterial) {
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

        private func materialARAssetName(_ material: OSOWalkMaterial) -> String {
            switch material {
            case .sand: "sand"
            case .stone: "rock"
            case .water: "water"
            case .branch: "branch"
            }
        }

        private func playSearchingMotion() {
            guard let body = sheepContainer?.childNodes.first else { return }
            resetSearchBody()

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

        private func playFoundCelebration() {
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

        private func stopRoaming() {
            roamingTask?.cancel()
            roamingTask = nil
            isRoamingWalking = false
            resetCuriousNode()
            resetSearchBody()

            if let sheepContainer,
               sheepContainer.action(forKey: "spatialMove") != nil {
                let visibleTransform = sheepContainer.presentation.simdTransform
                sheepContainer.removeAction(forKey: "spatialMove")
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0
                sheepContainer.simdTransform = visibleTransform
                SCNTransaction.commit()
            }
            setWalking(isWalkingRequested)
        }

        private func walkSheep(
            to target: simd_float4x4,
            duration: TimeInterval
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
            let stepCount = max(4, min(12, Int(ceil(distance / 0.075))))
            let turnDuration = min(0.18, duration * 0.12)
            let walkingDuration = max(0.4, duration - turnDuration)
            let halfStepDuration = walkingDuration / Double(stepCount * 2)
            let targetYaw = atan2(target.columns.2.x, target.columns.2.z)

            let turn = SCNAction.rotateTo(
                x: 0,
                y: CGFloat(targetYaw),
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

            sheepContainer.runAction(
                .sequence(steps),
                forKey: "spatialMove"
            )
        }

        private func randomRoamingTarget(
            on plane: ARPlaneAnchor
        ) -> simd_float4x4? {
            guard let sheepContainer else { return nil }

            let margin: Float = 0.10
            let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
            let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
            guard halfWidth > 0.02, halfDepth > 0.02 else { return nil }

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
            let worldTarget = simd_mul(plane.transform, localTarget)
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

        private func playCuriousLook() {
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

        private func resetCuriousNode() {
            guard let curiousNode else { return }
            curiousNode.removeAction(forKey: "curiousLook")
            if let curiousNodeBaseTransform {
                curiousNode.transform = curiousNodeBaseTransform
            }
        }

        private func resetSearchBody() {
            guard let body = sheepContainer?.childNodes.first else { return }
            body.removeAction(forKey: "searchingBody")
            body.removeAction(forKey: "walkSnackEating")
            if let modelBaseTransform {
                body.transform = modelBaseTransform
            }
        }

        private func targetOnPlane(
            _ plane: ARPlaneAnchor,
            cameraTransform: simd_float4x4
        ) -> simd_float4x4? {
            let cameraPosition = cameraTransform.columns.3
            let cameraLocal = simd_mul(
                simd_inverse(plane.transform),
                cameraPosition
            )
            let center = plane.center
            let direction = SIMD2<Float>(
                cameraLocal.x - center.x,
                cameraLocal.z - center.z
            )
            let distance = simd_length(direction)
            guard distance > 0.001 else { return nil }

            let normalizedDirection = direction / distance
            let desiredTravel = max(0, distance - 0.55)
            let unclampedTarget = SIMD2<Float>(center.x, center.z)
                + (normalizedDirection * desiredTravel)
            let margin: Float = 0.08
            let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
            let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
            let targetLocal = SIMD4<Float>(
                min(max(unclampedTarget.x, center.x - halfWidth), center.x + halfWidth),
                center.y,
                min(max(unclampedTarget.y, center.z - halfDepth), center.z + halfDepth),
                1
            )
            let targetPosition = simd_mul(plane.transform, targetLocal)

            return uprightFacingTransform(
                position: targetPosition,
                cameraPosition: cameraPosition
            )
        }

        private func uprightFacingTransform(
            position targetPosition: SIMD4<Float>,
            cameraPosition: SIMD4<Float>
        ) -> simd_float4x4 {
            let directionX = cameraPosition.x - targetPosition.x
            let directionZ = cameraPosition.z - targetPosition.z
            let yaw = atan2(directionX, directionZ)
            let cosine = cos(yaw)
            let sine = sin(yaw)

            var transform = matrix_identity_float4x4
            transform.columns.0 = SIMD4(cosine, 0, -sine, 0)
            transform.columns.1 = SIMD4(0, 1, 0, 0)
            transform.columns.2 = SIMD4(sine, 0, cosine, 0)
            transform.columns.3 = SIMD4(
                targetPosition.x,
                targetPosition.y,
                targetPosition.z,
                1
            )
            return transform
        }

        private func prepareWalkAnimation(in model: SCNNode) {
            addWalkAction(
                to: model.childNode(withName: "Foot_L", recursively: true),
                angle: 0.28,
                key: "leftFoot"
            )
            addWalkAction(
                to: model.childNode(withName: "Foot_R", recursively: true),
                angle: -0.28,
                key: "rightFoot"
            )
            addWalkAction(
                to: model.childNode(withName: "Arm_L", recursively: true),
                angle: -0.20,
                key: "leftArm"
            )
            addWalkAction(
                to: model.childNode(withName: "Arm_R", recursively: true),
                angle: 0.20,
                key: "rightArm"
            )
            addEarAction(
                to: model.childNode(withName: "Ear_L", recursively: true),
                angle: 0.32,
                key: "leftEar"
            )
            addEarAction(
                to: model.childNode(withName: "Ear_R", recursively: true),
                angle: -0.32,
                key: "rightEar"
            )

            if isWalkingRequested {
                setWalking(true)
            }
        }

        private func addWalkAction(
            to node: SCNNode?,
            angle: CGFloat,
            key: String
        ) {
            guard node != nil else { return }
            let forward = SCNAction.rotateBy(x: angle, y: 0, z: 0, duration: 0.16)
            let backward = SCNAction.rotateBy(x: -angle, y: 0, z: 0, duration: 0.16)
            walkActions[key] = SCNAction.repeatForever(
                .sequence([forward, backward])
            )
        }

        private func addEarAction(
            to node: SCNNode?,
            angle: CGFloat,
            key: String
        ) {
            guard node != nil else { return }
            let outward = SCNAction.rotateBy(x: 0, y: angle, z: 0, duration: 0.13)
            let inward = SCNAction.rotateBy(x: 0, y: -angle, z: 0, duration: 0.13)
            walkActions[key] = SCNAction.repeatForever(
                .sequence([outward, inward])
            )
        }

        private func setWalking(_ isWalking: Bool) {
            guard let model = sheepContainer?.childNodes.first else { return }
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
                if isWalking {
                    if node?.action(forKey: key) == nil {
                        node?.runAction(action, forKey: key)
                    }
                } else {
                    node?.removeAction(forKey: key)
                }
            }
        }

        private func setEating(_ isEating: Bool) {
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
                y: -0.025,
                z: 0,
                duration: 0.11
            )
            let nibbleUp = SCNAction.moveBy(
                x: 0,
                y: 0.025,
                z: 0,
                duration: 0.11
            )
            let nibble = SCNAction.repeat(
                .sequence([nibbleDown, nibbleUp]),
                count: 4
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
}
