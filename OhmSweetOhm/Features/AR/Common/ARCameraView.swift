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
    let isHandCommandTrainingActive: Bool
    let handCommandRequestID: Int
    let isHandTrainingActive: Bool
    let isHandTrackingEnabled: Bool
    let isPettingDetectionEnabled: Bool
    let handTrainingRequestID: Int
    let handTrainingApproachRequestID: Int
    let handHighFiveRequestID: Int
    let handTrainingSkill: Int
    let handTrainingRound: Int
    let handTrainingHintLevel: Int
    let isHandGestureLearned: Bool
    let everydayHandInvitationRequestID: Int
    let handTrackingPoint: CGPoint?
    let snackDragScreenPoint: CGPoint?
    let onSpaceReady: () -> Void
    let onTrainingActionTapped: (PetCamTrainingAction) -> Void
    let onTrainingMenuDismissRequested: () -> Void
    let onSheepOffscreenDirectionChanged: (CGPoint?) -> Void
    let onSheepFaceScreenPointChanged: (CGPoint?) -> Void
    let onPettingDetected: () -> Void
    let onCallFallDetected: () -> Void
    let onCallFallStateChanged: (Bool) -> Void
    let onSearchingMotionChanged: (Bool) -> Void
    let onHandPresenceChanged: (Bool, CGPoint?) -> Void
    let onHandSniffStarted: () -> Void
    let onHandGestureCompleted: () -> Void
    let onHandPawRetracted: () -> Void
    let onHandTrainingApproachCompleted: () -> Void
    let onEverydayHandContact: () -> Void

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
            isHandCommandTrainingActive: isHandCommandTrainingActive,
            handCommandRequestID: handCommandRequestID,
            isHandTrainingActive: isHandTrainingActive,
            isHandTrackingEnabled: isHandTrackingEnabled,
            isPettingDetectionEnabled: isPettingDetectionEnabled,
            handTrainingRequestID: handTrainingRequestID,
            handTrainingApproachRequestID: handTrainingApproachRequestID,
            handHighFiveRequestID: handHighFiveRequestID,
            handTrainingSkill: handTrainingSkill,
            handTrainingRound: handTrainingRound,
            handTrainingHintLevel: handTrainingHintLevel,
            isHandGestureLearned: isHandGestureLearned,
            everydayHandInvitationRequestID: everydayHandInvitationRequestID,
            handTrackingPoint: handTrackingPoint,
            snackDragScreenPoint: snackDragScreenPoint,
            onSpaceReady: onSpaceReady,
            onTrainingActionTapped: onTrainingActionTapped,
            onTrainingMenuDismissRequested: onTrainingMenuDismissRequested,
            onSheepOffscreenDirectionChanged: onSheepOffscreenDirectionChanged,
            onSheepFaceScreenPointChanged: onSheepFaceScreenPointChanged,
            onPettingDetected: onPettingDetected,
            onCallFallDetected: onCallFallDetected,
            onCallFallStateChanged: onCallFallStateChanged,
            onSearchingMotionChanged: onSearchingMotionChanged,
            onHandPresenceChanged: onHandPresenceChanged,
            onHandSniffStarted: onHandSniffStarted,
            onHandGestureCompleted: onHandGestureCompleted,
            onHandPawRetracted: onHandPawRetracted,
            onHandTrainingApproachCompleted: onHandTrainingApproachCompleted,
            onEverydayHandContact: onEverydayHandContact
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
            isHandCommandTrainingActive: isHandCommandTrainingActive,
            handCommandRequestID: handCommandRequestID,
            isHandTrainingActive: isHandTrainingActive,
            isHandTrackingEnabled: isHandTrackingEnabled,
            isPettingDetectionEnabled: isPettingDetectionEnabled,
            handTrainingRequestID: handTrainingRequestID,
            handTrainingApproachRequestID: handTrainingApproachRequestID,
            handHighFiveRequestID: handHighFiveRequestID,
            handTrainingSkill: handTrainingSkill,
            handTrainingRound: handTrainingRound,
            handTrainingHintLevel: handTrainingHintLevel,
            isHandGestureLearned: isHandGestureLearned,
            everydayHandInvitationRequestID: everydayHandInvitationRequestID,
            handTrackingPoint: handTrackingPoint,
            snackDragScreenPoint: snackDragScreenPoint,
            onSpaceReady: onSpaceReady,
            onTrainingActionTapped: onTrainingActionTapped,
            onTrainingMenuDismissRequested: onTrainingMenuDismissRequested,
            onSheepOffscreenDirectionChanged: onSheepOffscreenDirectionChanged,
            onSheepFaceScreenPointChanged: onSheepFaceScreenPointChanged,
            onPettingDetected: onPettingDetected,
            onCallFallDetected: onCallFallDetected,
            onCallFallStateChanged: onCallFallStateChanged,
            onSearchingMotionChanged: onSearchingMotionChanged,
            onHandPresenceChanged: onHandPresenceChanged,
            onHandSniffStarted: onHandSniffStarted,
            onHandGestureCompleted: onHandGestureCompleted,
            onHandPawRetracted: onHandPawRetracted,
            onHandTrainingApproachCompleted: onHandTrainingApproachCompleted,
            onEverydayHandContact: onEverydayHandContact
        )
    }

    static func dismantleUIView(_ uiView: ARSCNView, coordinator: Coordinator) {
        coordinator.stop()
        uiView.session.pause()
    }

    @MainActor
    final class Coordinator: NSObject {
        private weak var sceneView: ARSCNView?
        private var placementTask: Task<Void, Never>?
        private var roamingTask: Task<Void, Never>?
        private var discoveryTask: Task<Void, Never>?
        private var walkFeedingTask: Task<Void, Never>?
        private var trainingWaitTask: Task<Void, Never>?
        private var trainingBookTimeoutTask: Task<Void, Never>?
        private var handTrackingTask: Task<Void, Never>?
        private var handPawAttemptTask: Task<Void, Never>?
        private var handSniffTask: Task<Void, Never>?
        private var everydayInvitationTask: Task<Void, Never>?
        private var pettingReactionTask: Task<Void, Never>?
        private var callReactionTask: Task<Void, Never>?
        private weak var rescuePanRecognizer: UIPanGestureRecognizer?
        private var screenTrackingDisplayLink: CADisplayLink?
        private let handDetectionQueue = DispatchQueue(
            label: "com.ohmsweetohm.hand-pose",
            qos: .userInitiated
        )
        private var sheepContainer: SCNNode?
        private var isYangpakaModel = false
        private var yangpakaEyeMorpher: SCNMorpher?
        private var yangpakaEyeTargets: [String: Int] = [:]
        private var yangpakaEyeAnimationStart = CACurrentMediaTime()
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
        private var isHandCommandTrainingActiveRequested = false
        private var isWaitingAtTrainingMenu = false
        private var isHandTrainingActiveRequested = false
        private var handTrainingSkill = 0
        private var handTrainingRound = 0
        private var appliedHandTrainingHintLevel = 0
        private var isHandGestureLearnedRequested = false
        private var isEverydayInvitationActive = false
        private var appliedEverydayHandInvitationRequestID = 0
        private var everydayInvitationCooldownUntil = Date.distantPast
        private var latestOpenPalmPoint: CGPoint?
        private var latestOpenPalmDate = Date.distantPast
        private var isHandTrackingRequestedByUI = false
        private var isHandTrackingEnabledRequested = false
        private var isPettingDetectionEnabledRequested = false
        private var isHandDetectionInFlight = false
        private var handMissingFrameCount = 0
        private var openPalmFrameCount = 0
        private var didCompleteHandGesture = false
        private var isHandSniffing = false
        private var hasSniffedCurrentHand = false
        private var isFollowingHand = false
        private var isHandFollowMoving = false
        private var handFollowReadyAt = Date.distantPast
        private var lastHandFollowUpdate = Date.distantPast
        private var lastHandFollowTarget: SIMD3<Float>?
        private var handFollowMoveID = 0
        private var sniffModelStartTransform: SCNMatrix4?
        private var sniffHeadStartTransform: SCNMatrix4?
        private var lastAppliedHandTrackingPoint: CGPoint?
        private var isFollowingSnack = false
        private var lastSnackPursuitDate = Date.distantPast
        private var lastSnackTarget: SIMD3<Float>?
        private var lastSnackGazePoint: CGPoint?
        private var isRoamingWalking = false
        private var isApproachingCamera = false
        private var appliedCloseUp: Bool?
        private var appliedEating: Bool?
        private var appliedCallRequestID = 0
        private var appliedHandTrainingRequestID = 0
        private var appliedHandTrainingApproachRequestID = 0
        private var appliedHandHighFiveRequestID = 0
        private var appliedHandCommandRequestID = 0
        private var appliedDiscoveryEventID = 0
        private var appliedWalkSnackFeedEventID = 0
        private var pendingWalkSnackFeed = false
        private var pendingDiscoveredMaterial: OSOWalkMaterial?
        private var walkActions: [String: SCNAction] = [:]
        private var modelBaseTransform: SCNMatrix4?
        private var heldMaterialNode: SCNNode?
        private var trainingBookNode: SCNNode?
        private weak var offeredPawNode: SCNNode?
        private var offeredPawBaseTransform: SCNMatrix4?
        private var onSpaceReady: (() -> Void)?
        private var onTrainingActionTapped: ((PetCamTrainingAction) -> Void)?
        private var onTrainingMenuDismissRequested: (() -> Void)?
        private var onSheepOffscreenDirectionChanged: ((CGPoint?) -> Void)?
        private var onSheepFaceScreenPointChanged: ((CGPoint?) -> Void)?
        private var onPettingDetected: (() -> Void)?
        private var onCallFallDetected: (() -> Void)?
        private var onCallFallStateChanged: ((Bool) -> Void)?
        private var onSearchingMotionChanged: ((Bool) -> Void)?
        private var lastReportedOffscreenDirection: CGPoint?
        private var lastReportedFaceScreenPoint: CGPoint?
        private var lastPettingHandPoint: CGPoint?
        private var pettingTravel: CGFloat = 0
        private var pettingNearbyFrameCount = 0
        private var pettingCooldownUntil = Date.distantPast
        private var isAwaitingCallFallRescue = false
        private var rescuePinchStartPoint: CGPoint?
        private var rescueTouchStartPoint: CGPoint?
        private var rescueSheepStartEulerAngles: SCNVector3?
        private var callFallFloorY: Float?
        private var rescuePinchMissingFrameCount = 0
        private var onHandPresenceChanged: ((Bool, CGPoint?) -> Void)?
        private var onHandSniffStarted: (() -> Void)?
        private var onHandGestureCompleted: (() -> Void)?
        private var onHandPawRetracted: (() -> Void)?
        private var onHandTrainingApproachCompleted: (() -> Void)?
        private var onEverydayHandContact: (() -> Void)?

        func attach(to sceneView: ARSCNView) {
            self.sceneView = sceneView
            let tapRecognizer = UITapGestureRecognizer(
                target: self,
                action: #selector(handleSceneTap(_:))
            )
            tapRecognizer.cancelsTouchesInView = false
            sceneView.addGestureRecognizer(tapRecognizer)
            let panRecognizer = UIPanGestureRecognizer(
                target: self,
                action: #selector(handleRescuePan(_:))
            )
            panRecognizer.maximumNumberOfTouches = 1
            panRecognizer.cancelsTouchesInView = false
            panRecognizer.isEnabled = false
            sceneView.addGestureRecognizer(panRecognizer)
            rescuePanRecognizer = panRecognizer
            let displayLink = CADisplayLink(
                target: self,
                selector: #selector(updateSheepScreenDirection)
            )
            displayLink.preferredFramesPerSecond = 15
            displayLink.add(to: .main, forMode: .common)
            screenTrackingDisplayLink = displayLink
        }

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

        private func hasConnectedYangpakaRig(_ model: SCNNode) -> Bool {
            guard let foot = model.childNode(withName: "foot_L", recursively: true),
                  let body = model.childNode(withName: "model_part1", recursively: true),
                  let skinner = body.skinner else { return false }
            return skinner.bones.contains(where: { $0 === foot })
        }

        private func prepareYangpakaSceneKitModel(_ model: SCNNode) {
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
            isHandCommandTrainingActive: Bool,
            handCommandRequestID: Int,
            isHandTrainingActive: Bool,
            isHandTrackingEnabled: Bool,
            isPettingDetectionEnabled: Bool,
            handTrainingRequestID: Int,
            handTrainingApproachRequestID: Int,
            handHighFiveRequestID: Int,
            handTrainingSkill: Int,
            handTrainingRound: Int,
            handTrainingHintLevel: Int,
            isHandGestureLearned: Bool,
            everydayHandInvitationRequestID: Int,
            handTrackingPoint: CGPoint?,
            snackDragScreenPoint: CGPoint?,
            onSpaceReady: @escaping () -> Void,
            onTrainingActionTapped: @escaping (PetCamTrainingAction) -> Void,
            onTrainingMenuDismissRequested: @escaping () -> Void,
            onSheepOffscreenDirectionChanged: @escaping (CGPoint?) -> Void,
            onSheepFaceScreenPointChanged: @escaping (CGPoint?) -> Void,
            onPettingDetected: @escaping () -> Void,
            onCallFallDetected: @escaping () -> Void,
            onCallFallStateChanged: @escaping (Bool) -> Void,
            onSearchingMotionChanged: @escaping (Bool) -> Void,
            onHandPresenceChanged: @escaping (Bool, CGPoint?) -> Void,
            onHandSniffStarted: @escaping () -> Void,
            onHandGestureCompleted: @escaping () -> Void,
            onHandPawRetracted: @escaping () -> Void,
            onHandTrainingApproachCompleted: @escaping () -> Void,
            onEverydayHandContact: @escaping () -> Void
        ) {
            let walkModeChanged = isWalkModeActiveRequested != isWalkModeActive
            let trainingMenuChanged = isTrainingMenuPresentedRequested
                != isTrainingMenuPresented
            let handTrainingChanged = isHandTrainingActiveRequested
                != isHandTrainingActive
            let receivedHandTrainingRequest = appliedHandTrainingRequestID
                != handTrainingRequestID
            let receivedHandTrainingApproach = appliedHandTrainingApproachRequestID
                != handTrainingApproachRequestID
            let receivedHighFiveRequest = appliedHandHighFiveRequestID
                != handHighFiveRequestID
            let receivedHandCommand = appliedHandCommandRequestID
                != handCommandRequestID
            let handHintChanged = appliedHandTrainingHintLevel
                != handTrainingHintLevel
            let receivedEverydayInvitation = appliedEverydayHandInvitationRequestID
                != everydayHandInvitationRequestID
            let receivedNewCall = appliedCallRequestID != callRequestID
            appliedCallRequestID = callRequestID
            appliedHandTrainingRequestID = handTrainingRequestID
            appliedHandTrainingApproachRequestID = handTrainingApproachRequestID
            appliedHandHighFiveRequestID = handHighFiveRequestID
            appliedHandCommandRequestID = handCommandRequestID
            appliedHandTrainingHintLevel = handTrainingHintLevel
            appliedEverydayHandInvitationRequestID = everydayHandInvitationRequestID
            self.onSpaceReady = onSpaceReady
            self.onTrainingActionTapped = onTrainingActionTapped
            self.onTrainingMenuDismissRequested = onTrainingMenuDismissRequested
            self.onSheepOffscreenDirectionChanged = onSheepOffscreenDirectionChanged
            self.onSheepFaceScreenPointChanged = onSheepFaceScreenPointChanged
            self.onPettingDetected = onPettingDetected
            self.onCallFallDetected = onCallFallDetected
            self.onCallFallStateChanged = onCallFallStateChanged
            self.onSearchingMotionChanged = onSearchingMotionChanged
            self.onHandPresenceChanged = onHandPresenceChanged
            self.onHandSniffStarted = onHandSniffStarted
            self.onHandGestureCompleted = onHandGestureCompleted
            self.onHandPawRetracted = onHandPawRetracted
            self.onHandTrainingApproachCompleted = onHandTrainingApproachCompleted
            self.onEverydayHandContact = onEverydayHandContact
            isVisibleRequested = isVisible
            isWalkingRequested = isWalking
            isCloseUpRequested = isCloseUp
            isEatingRequested = isEating
            isWalkModeActiveRequested = isWalkModeActive
            isTrainingMenuPresentedRequested = isTrainingMenuPresented
            isHandCommandTrainingActiveRequested = isHandCommandTrainingActive
            isHandTrainingActiveRequested = isHandTrainingActive
            self.handTrainingSkill = handTrainingSkill
            self.handTrainingRound = handTrainingRound
            isHandGestureLearnedRequested = isHandGestureLearned
            isHandTrackingRequestedByUI = isHandTrackingEnabled
            isPettingDetectionEnabledRequested = isPettingDetectionEnabled
            if !isHandGestureLearned || !isPettingDetectionEnabled
                || isHandTrainingActive || isTrainingMenuPresented || isWalkModeActive {
                endEverydayHandInvitationIfNeeded()
            }
            if !isPettingDetectionEnabled {
                resetPettingTracking()
            }
            sheepContainer?.isHidden = !isVisible || !isPlaced
            setHandTrackingEnabled(
                isHandTrackingEnabled
                    || isPettingDetectionEnabled
                    || isAwaitingCallFallRescue
            )

            if snackDragScreenPoint != nil, isPlaced, !isWalkModeActive {
                if !isFollowingSnack {
                    stopRoaming()
                    isFollowingSnack = true
                    playSnackExcitement()
                }
            } else if isFollowingSnack {
                endSnackPursuit()
            }

            if trainingMenuChanged && !isTrainingMenuPresented {
                stopTrainingWait()
            }

            if isFollowingSnack {
                // Drag pursuit owns the sheep's movement until the snack is released.
            } else if isHandTrainingActive {
                if !isFollowingHand {
                    stopRoaming()
                }
            } else if isHandCommandTrainingActive {
                stopRoaming()
            } else if isEverydayInvitationActive {
                // Keep the character in place while it waits for a familiar hand.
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
            } else if isApproachingCamera {
                // Re-rendering the AR view must not cancel an active approach.
            } else if isCloseUp || isEating || !isVisible || receivedNewCall {
                stopRoaming()
            } else if isPlaced {
                scheduleRoamingIfNeeded()
            }
            setEating(isEating)
            setWalking(
                (isWalkingRequested || isRoamingWalking || isHandSniffing
                    || isHandFollowMoving) && !isEating
            )
            if let snackDragScreenPoint, isFollowingSnack {
                followSnack(at: snackDragScreenPoint)
            }

            if receivedHandTrainingRequest, isPlaced {
                presentHandOffer()
            }
            if handHintChanged, handTrainingHintLevel > 0,
               isHandTrainingActive, isPlaced {
                playHandInvitationHint(level: handTrainingHintLevel)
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
            if receivedHandCommand, isPlaced {
                playHandCommandPaw()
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
                playCalledGreetingAndApproach()
                return
            }

            if receivedHandTrainingApproach, isPlaced {
                appliedCloseUp = true
                isApproachingCamera = true
                let requestID = handTrainingApproachRequestID
                moveSheep(isCloseUp: true) { [weak self] in
                    guard let self,
                          self.appliedHandTrainingApproachRequestID == requestID else { return }
                    self.isApproachingCamera = false
                    self.isRoamingWalking = false
                    self.setWalking(false)
                    self.onHandTrainingApproachCompleted?()
                }
                isRoamingWalking = true
                setWalking(true)
                return
            }

            if receivedEverydayInvitation, isPlaced,
               isHandGestureLearned, isPettingDetectionEnabled {
                startEverydayHandInvitation()
                return
            }

            scheduleEverydayHandInvitationIfNeeded()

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
            trainingBookTimeoutTask?.cancel()
            handTrackingTask?.cancel()
            handPawAttemptTask?.cancel()
            handSniffTask?.cancel()
            everydayInvitationTask?.cancel()
            pettingReactionTask?.cancel()
            callReactionTask?.cancel()
            if isAwaitingCallFallRescue {
                onCallFallStateChanged?(false)
            }
            isAwaitingCallFallRescue = false
            rescuePanRecognizer?.isEnabled = false
            screenTrackingDisplayLink?.invalidate()
            screenTrackingDisplayLink = nil
            onSheepOffscreenDirectionChanged?(nil)
            onSheepFaceScreenPointChanged?(nil)
            heldMaterialNode?.removeFromParentNode()
            trainingBookNode?.removeFromParentNode()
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

            let cameraPosition = frame.camera.transform.columns.3
            guard let worldCenter = placementPosition(
                on: plane,
                cameraPosition: cameraPosition
            ), horizontalDistance(worldCenter, cameraPosition) <= 1.9 else {
                return false
            }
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
            onSpaceReady?()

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

            // Show the book on the recognized floor as soon as the paw button
            // is tapped; the sheep can arrive beside it afterward.
            placeTrainingBook(beside: target)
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
            trainingBookTimeoutTask?.cancel()
            trainingBookTimeoutTask = nil
            isWaitingAtTrainingMenu = false
            isRoamingWalking = false
            foldTrainingBook()
            setWalking(isWalkingRequested)
        }

        private func placeTrainingBook(beside sheepTransform: simd_float4x4) {
            guard let sceneView else { return }

            trainingBookTimeoutTask?.cancel()
            trainingBookNode?.removeFromParentNode()

            let book = SCNNode()
            book.name = "ARTrainingBook"

            let cover = SCNBox(
                width: 0.32,
                height: 0.012,
                length: 0.21,
                chamferRadius: 0.012
            )
            let coverMaterial = SCNMaterial()
            coverMaterial.lightingModel = .physicallyBased
            coverMaterial.diffuse.contents = UIColor(
                red: 0.96,
                green: 0.43,
                blue: 0.18,
                alpha: 1
            )
            coverMaterial.roughness.contents = 0.72
            cover.materials = [coverMaterial]
            let coverNode = SCNNode(geometry: cover)
            coverNode.position.y = 0.008
            book.addChildNode(coverNode)

            let pages = SCNBox(
                width: 0.30,
                height: 0.010,
                length: 0.195,
                chamferRadius: 0.010
            )
            let pageMaterial = SCNMaterial()
            pageMaterial.lightingModel = .physicallyBased
            pageMaterial.diffuse.contents = UIColor(
                red: 1,
                green: 0.97,
                blue: 0.87,
                alpha: 1
            )
            pageMaterial.roughness.contents = 0.92
            pages.materials = [pageMaterial]
            let pagesNode = SCNNode(geometry: pages)
            pagesNode.position.y = 0.019
            book.addChildNode(pagesNode)

            let label = SCNPlane(width: 0.27, height: 0.165)
            label.cornerRadius = 0.008
            let labelMaterial = SCNMaterial()
            labelMaterial.diffuse.contents = trainingBookCoverImage()
            labelMaterial.isDoubleSided = true
            labelMaterial.lightingModel = .constant
            label.materials = [labelMaterial]
            let labelNode = SCNNode(geometry: label)
            labelNode.eulerAngles.x = -.pi / 2
            labelNode.position.y = 0.025
            book.addChildNode(labelNode)

            var bookTransform = sheepTransform
            let localOffset = SIMD4<Float>(0.35, 0, 0.04, 1)
            bookTransform.columns.3 = simd_mul(sheepTransform, localOffset)
            book.simdTransform = bookTransform
            book.opacity = 1
            book.scale = SCNVector3(0.82, 0.82, 0.82)
            sceneView.scene.rootNode.addChildNode(book)
            trainingBookNode = book
            addTrainingActionButtons(to: book)

            let appear = SCNAction.group([
                .scale(to: 1, duration: 0.20),
                .moveBy(x: 0, y: 0.018, z: 0, duration: 0.20)
            ])
            appear.timingMode = .easeOut
            book.runAction(appear, forKey: "trainingBookAppear")
            scheduleTrainingBookTimeout()
        }

        private func scheduleTrainingBookTimeout() {
            trainingBookTimeoutTask?.cancel()
            trainingBookTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard
                    !Task.isCancelled,
                    let self,
                    isTrainingMenuPresentedRequested
                else { return }

                trainingBookTimeoutTask = nil
                foldTrainingBook()
                onTrainingMenuDismissRequested?()
            }
        }

        private func foldTrainingBook() {
            trainingBookTimeoutTask?.cancel()
            trainingBookTimeoutTask = nil
            guard let book = trainingBookNode else { return }
            trainingBookNode = nil

            let buttons = book.childNodes.filter {
                $0.name?.hasPrefix("TrainingAction:") == true
            }
            for (index, button) in buttons.enumerated() {
                button.removeAction(forKey: "trainingActionPop")
                let delay = SCNAction.wait(duration: Double(index) * 0.025)
                let tuck = SCNAction.group([
                    .move(to: SCNVector3(0, 0.045, 0), duration: 0.18),
                    .scale(to: 0.02, duration: 0.18),
                    .fadeOut(duration: 0.13)
                ])
                tuck.timingMode = .easeIn
                button.runAction(.sequence([delay, tuck]))
            }

            let closeDelay = SCNAction.wait(duration: 0.24)
            let close = SCNAction.group([
                .scale(to: 0.12, duration: 0.24),
                .fadeOut(duration: 0.20),
                .moveBy(x: 0, y: -0.018, z: 0, duration: 0.22)
            ])
            close.timingMode = .easeIn
            book.runAction(
                .sequence([closeDelay, close, .removeFromParentNode()]),
                forKey: "trainingBookFold"
            )
        }

        private func addTrainingActionButtons(to book: SCNNode) {
            let angles: [Float] = [65, 32, 0, -32, -65]

            for (index, action) in PetCamTrainingAction.allCases.enumerated() {
                let plane = SCNPlane(width: 0.31, height: 0.092)
                plane.cornerRadius = 0.046
                let material = SCNMaterial()
                material.diffuse.contents = trainingActionButtonImage(title: action.title)
                material.lightingModel = .constant
                material.isDoubleSided = true
                material.writesToDepthBuffer = false
                plane.materials = [material]

                let button = SCNNode(geometry: plane)
                button.name = "TrainingAction:\(action.rawValue)"
                button.renderingOrder = 80
                button.constraints = [SCNBillboardConstraint()]

                let radians = angles[index] * .pi / 180
                let target = SCNVector3(
                    -0.28 + (cos(radians) * 0.38),
                    0.48 + (sin(radians) * 0.38),
                    0.025
                )
                button.position = SCNVector3(0, 0.045, 0)
                button.scale = SCNVector3(0.02, 0.02, 0.02)
                button.opacity = 0
                book.addChildNode(button)

                let delay = SCNAction.wait(duration: 0.20 + (Double(index) * 0.075))
                let pop = SCNAction.group([
                    .move(to: target, duration: 0.38),
                    .scale(to: 1, duration: 0.34),
                    .fadeIn(duration: 0.20)
                ])
                pop.timingMode = .easeOut
                let settle = SCNAction.sequence([
                    .scale(to: 1.07, duration: 0.10),
                    .scale(to: 1, duration: 0.12)
                ])
                button.runAction(
                    .sequence([delay, pop, settle]),
                    forKey: "trainingActionPop"
                )
            }
        }

        private func trainingActionButtonImage(title: String) -> UIImage {
            let size = CGSize(width: 620, height: 184)
            return UIGraphicsImageRenderer(size: size).image { context in
                let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 7, dy: 7)
                let path = UIBezierPath(roundedRect: bounds, cornerRadius: 88)
                UIColor.white.withAlphaComponent(0.90).setFill()
                path.fill()
                UIColor.white.setStroke()
                path.lineWidth = 7
                path.stroke()

                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                paragraph.lineBreakMode = .byClipping
                (title as NSString).draw(
                    in: CGRect(x: 34, y: 54, width: 552, height: 76),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 48, weight: .bold),
                        .foregroundColor: UIColor(white: 0.24, alpha: 1),
                        .paragraphStyle: paragraph
                    ]
                )
            }
        }

        @objc
        private func handleSceneTap(_ recognizer: UITapGestureRecognizer) {
            guard
                isTrainingMenuPresentedRequested,
                let sceneView
            else { return }

            let location = recognizer.location(in: sceneView)
            guard let hit = sceneView.hitTest(location).first(where: { result in
                trainingAction(from: result.node) != nil
            }), let action = trainingAction(from: hit.node) else { return }

            hit.node.runAction(
                .sequence([
                    .scale(to: 0.90, duration: 0.07),
                    .scale(to: 1.06, duration: 0.09)
                ])
            )
            foldTrainingBook()
            onTrainingActionTapped?(action)
        }

        @objc
        private func handleRescuePan(_ recognizer: UIPanGestureRecognizer) {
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

        @objc
        private func updateSheepScreenDirection() {
            updateYangpakaEyes()
            guard
                isPlaced,
                isVisibleRequested,
                let sceneView,
                let sheepContainer,
                !sheepContainer.isHidden,
                let cameraNode = sceneView.pointOfView
            else {
                reportOffscreenDirection(nil)
                reportFaceScreenPoint(nil)
                return
            }

            let worldPosition = sheepContainer.presentation.worldPosition
            let cameraPosition = cameraNode.convertPosition(worldPosition, from: nil)
            let projected = sceneView.projectPoint(worldPosition)
            let bounds = sceneView.bounds.insetBy(dx: 28, dy: 52)
            let isInFront = cameraPosition.z < 0
            let isOnScreen = isInFront
                && projected.z >= 0
                && projected.z <= 1
                && bounds.contains(CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y)))

            let faceWorldPosition = curiousNode?.presentation.worldPosition
                ?? SCNVector3(worldPosition.x, worldPosition.y + 0.28, worldPosition.z)
            let projectedFace = sceneView.projectPoint(faceWorldPosition)
            let facePoint = CGPoint(
                x: CGFloat(projectedFace.x),
                y: CGFloat(projectedFace.y)
            )
            if isInFront,
               projectedFace.z >= 0,
               projectedFace.z <= 1,
               sceneView.bounds.insetBy(dx: -40, dy: -40).contains(facePoint) {
                reportFaceScreenPoint(facePoint)
            } else {
                reportFaceScreenPoint(nil)
            }

            guard !isOnScreen else {
                reportOffscreenDirection(nil)
                return
            }

            let rawDirection: CGPoint
            if isInFront, projected.x.isFinite, projected.y.isFinite {
                rawDirection = CGPoint(
                    x: CGFloat(projected.x) - sceneView.bounds.midX,
                    y: CGFloat(projected.y) - sceneView.bounds.midY
                )
            } else {
                rawDirection = CGPoint(
                    x: -CGFloat(cameraPosition.x),
                    y: max(0.35, CGFloat(cameraPosition.z))
                )
            }

            let length = max(0.001, hypot(rawDirection.x, rawDirection.y))
            reportOffscreenDirection(
                CGPoint(
                    x: rawDirection.x / length,
                    y: rawDirection.y / length
                )
            )
        }

        private func updateYangpakaEyes() {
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

        private func reportOffscreenDirection(_ direction: CGPoint?) {
            if let direction, let previous = lastReportedOffscreenDirection,
               hypot(direction.x - previous.x, direction.y - previous.y) < 0.025 {
                return
            }
            if direction == nil, lastReportedOffscreenDirection == nil {
                return
            }
            lastReportedOffscreenDirection = direction
            onSheepOffscreenDirectionChanged?(direction)
        }

        private func reportFaceScreenPoint(_ point: CGPoint?) {
            if let point, let previous = lastReportedFaceScreenPoint,
               hypot(point.x - previous.x, point.y - previous.y) < 1.5 {
                return
            }
            if point == nil, lastReportedFaceScreenPoint == nil {
                return
            }
            lastReportedFaceScreenPoint = point
            onSheepFaceScreenPointChanged?(point)
        }

        private func trainingAction(from node: SCNNode) -> PetCamTrainingAction? {
            var candidate: SCNNode? = node
            while let current = candidate {
                if let name = current.name,
                   name.hasPrefix("TrainingAction:"),
                   let action = PetCamTrainingAction(
                       rawValue: String(name.dropFirst("TrainingAction:".count))
                   ) {
                    return action
                }
                candidate = current.parent
            }
            return nil
        }

        private func trainingBookCoverImage() -> UIImage {
            let size = CGSize(width: 540, height: 330)
            return UIGraphicsImageRenderer(size: size).image { context in
                UIColor(
                    red: 1,
                    green: 0.98,
                    blue: 0.91,
                    alpha: 1
                ).setFill()
                context.fill(CGRect(origin: .zero, size: size))

                UIColor.black.withAlphaComponent(0.10).setStroke()
                context.cgContext.setLineWidth(3)
                context.cgContext.move(to: CGPoint(x: size.width / 2, y: 18))
                context.cgContext.addLine(to: CGPoint(x: size.width / 2, y: size.height - 18))
                context.cgContext.strokePath()

                let symbol = UIImage(
                    systemName: "pawprint.fill",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 78, weight: .bold)
                )?.withTintColor(
                    UIColor(red: 0.96, green: 0.43, blue: 0.18, alpha: 1),
                    renderingMode: .alwaysOriginal
                )
                symbol?.draw(in: CGRect(x: 96, y: 78, width: 92, height: 92))

                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                ("훈련 노트" as NSString).draw(
                    in: CGRect(x: 286, y: 117, width: 220, height: 70),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 42, weight: .bold),
                        .foregroundColor: UIColor(white: 0.22, alpha: 1),
                        .paragraphStyle: paragraph
                    ]
                )
            }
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
        ) -> (
            isPresent: Bool,
            isOpenPalm: Bool,
            point: CGPoint?,
            isPinching: Bool,
            pinchPoint: CGPoint?
        ) {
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
            else { return (false, false, nil, false, nil) }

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
            let thumbTip = try? observation.recognizedPoint(.thumbTip)
            let indexTip = try? observation.recognizedPoint(.indexTip)
            let hasReliablePinchPoints = (thumbTip?.confidence ?? 0) > 0.25
                && (indexTip?.confidence ?? 0) > 0.25
            let pinchDistance = hasReliablePinchPoints
                ? distance(thumbTip!.location, indexTip!.location)
                : .greatestFiniteMagnitude
            let pinchPoint = hasReliablePinchPoints
                ? CGPoint(
                    x: (thumbTip!.location.x + indexTip!.location.x) * 0.5,
                    y: (thumbTip!.location.y + indexTip!.location.y) * 0.5
                )
                : nil
            return (
                true,
                extendedFingerCount >= 3,
                point,
                pinchDistance <= 0.10,
                pinchPoint
            )
        }

        nonisolated private static func distance(
            _ lhs: CGPoint,
            _ rhs: CGPoint
        ) -> CGFloat {
            hypot(lhs.x - rhs.x, lhs.y - rhs.y)
        }

        private func handleHandDetection(
            _ result: (
                isPresent: Bool,
                isOpenPalm: Bool,
                point: CGPoint?,
                isPinching: Bool,
                pinchPoint: CGPoint?
            )
        ) {
            isHandDetectionInFlight = false
            guard isHandTrackingEnabledRequested else { return }

            if result.isPresent {
                if isAwaitingCallFallRescue {
                    if rescueTouchStartPoint == nil {
                        let handPoint = result.isPinching
                            ? result.pinchPoint
                            : (result.isOpenPalm ? result.point : nil)
                        if let handPoint {
                            handleCallFallRescueHand(at: handPoint)
                        } else {
                            handleCallFallRescueHandMissing()
                        }
                    }
                } else if isPettingDetectionEnabledRequested,
                   !isHandTrainingActiveRequested,
                   !isEverydayInvitationActive,
                   let point = result.point {
                    handlePettingHand(at: point)
                }
            } else {
                if isAwaitingCallFallRescue {
                    handleCallFallRescueHandMissing()
                }
                if isPettingDetectionEnabledRequested,
                   handMissingFrameCount >= 2 {
                    resetPettingTracking()
                }
            }

            if isHandTrainingActiveRequested || isEverydayInvitationActive {
                if result.isOpenPalm, let point = result.point {
                    handMissingFrameCount = 0
                    openPalmFrameCount += 1
                    latestOpenPalmPoint = point
                    latestOpenPalmDate = .now
                    if isHandTrainingActiveRequested {
                        onHandPresenceChanged?(true, point)
                    }
                    if openPalmFrameCount >= 3 {
                        if isHandTrainingActiveRequested {
                            startHandSniff(near: point)
                            if isFollowingHand {
                                followTrainingHand(at: point)
                            }
                        }
                        scheduleHandPawAttempt(near: point)
                    }
                } else {
                    handMissingFrameCount += 1
                    if handMissingFrameCount >= 3 {
                        openPalmFrameCount = 0
                        latestOpenPalmPoint = nil
                        stopHandSniff()
                        stopFollowingHand()
                        hasSniffedCurrentHand = false
                    }
                    if handMissingFrameCount == 3 {
                        if isHandTrainingActiveRequested {
                            onHandPresenceChanged?(false, nil)
                        }
                        retractHandPawAttempt()
                        startHandInvitation()
                    }
                }
            } else if !result.isPresent {
                handMissingFrameCount += 1
                openPalmFrameCount = 0
            } else {
                handMissingFrameCount = 0
            }
        }

        private func handlePettingHand(at normalizedPoint: CGPoint) {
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

        private func resetPettingTracking() {
            lastPettingHandPoint = nil
            pettingTravel = 0
            pettingNearbyFrameCount = 0
        }

        private func startCallFallStruggle() {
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

        private func handleCallFallRescueHand(at normalizedPoint: CGPoint) {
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

        private func handleCallFallRescueHandMissing() {
            guard isAwaitingCallFallRescue,
                  rescuePinchStartPoint != nil,
                  rescueTouchStartPoint == nil else { return }
            rescuePinchMissingFrameCount += 1
            guard rescuePinchMissingFrameCount >= 8 else { return }
            cancelCallFallRescueGesture()
        }

        private func beginCallFallRescueGesture() {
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

        private func advanceCallFallRescue(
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

        private func cancelCallFallRescueGesture() {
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

        private func completeCallFallRescue() {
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

        private func resetCallFallRescueTracking() {
            rescuePinchStartPoint = nil
            rescueTouchStartPoint = nil
            rescueSheepStartEulerAngles = nil
            rescuePinchMissingFrameCount = 0
        }

        private func playPettingHappiness() {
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

        private func showPettingHearts() {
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

        private func presentHandOffer() {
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

        private func scheduleEverydayHandInvitationIfNeeded() {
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

        private func startEverydayHandInvitation() {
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

        private func endEverydayHandInvitationIfNeeded() {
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

        private func startHandInvitation() {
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

        private func playHandInvitationHint(level: Int) {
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

        private func showHandInvitationSparkle(near paw: SCNNode) {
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

        private func lookTowardDetectedHand(at point: CGPoint) {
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

        private func startHandSniff(near handPoint: CGPoint) {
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

        private func stopHandSniff() {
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

        private func followTrainingHand(at handPoint: CGPoint) {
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

        private func haltHandFollowMovement() {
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

        private func stopFollowingHand() {
            isFollowingHand = false
            handFollowReadyAt = .distantPast
            lastHandFollowUpdate = .distantPast
            haltHandFollowMovement()
        }

        private func scheduleHandPawAttempt(near handPoint: CGPoint) {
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

        private func retractHandPawAttempt() {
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

        private func playHandCommandPaw() {
            guard let model = sheepContainer?.childNodes.first,
                  let paw = model.childNode(withName: "Arm_R", recursively: true)
                    ?? model.childNode(withName: "Foot_R", recursively: true) else { return }
            stopRoaming()
            setWalking(false)

            let restingTransform = paw.presentation.transform
            paw.removeAction(forKey: "handCommandPaw")
            paw.transform = restingTransform
            let pawLift: CGFloat = isYangpakaModel ? 0.018 : 0.12
            let pawReach: CGFloat = isYangpakaModel ? 0.025 : 0.14
            let lift = SCNAction.group([
                .moveBy(x: 0, y: pawLift, z: pawReach, duration: 0.38),
                .rotateBy(x: -0.48, y: 0, z: -0.08, duration: 0.38)
            ])
            lift.timingMode = .easeOut
            let lower = SCNAction.group([
                .moveBy(x: 0, y: -pawLift, z: -pawReach, duration: 0.40),
                .rotateBy(x: 0.48, y: 0, z: 0.08, duration: 0.40)
            ])
            lower.timingMode = .easeInEaseOut
            paw.runAction(
                .sequence([lift, .wait(duration: 0.72), lower]),
                forKey: "handCommandPaw"
            )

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

        private func playHandHighFive() {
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

        private func playHandTrainingNibble() {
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

        private func playCalledGreetingAndApproach() {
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

        private func beginCalledApproach(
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

        private func moveSheep(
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

        private func scheduleRoamingIfNeeded() {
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

        private func playSnackExcitement() {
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

        private func followSnack(at point: CGPoint) {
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

        private func endSnackPursuit() {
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

        private func walkSheep(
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

        private func randomRoamingTarget(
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

        private func placementPosition(
            on plane: ARPlaneAnchor,
            cameraPosition: SIMD4<Float>
        ) -> SIMD4<Float>? {
            let margin: Float = 0.10
            let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
            let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
            guard halfWidth > 0.02, halfDepth > 0.02 else { return nil }

            let cameraLocal = simd_mul(simd_inverse(plane.transform), cameraPosition)
            let preferred = SIMD2<Float>(plane.center.x, plane.center.z)
            let fromCamera = preferred - SIMD2<Float>(cameraLocal.x, cameraLocal.z)
            let distance = simd_length(fromCamera)
            let direction = distance > 0.001
                ? fromCamera / distance
                : SIMD2<Float>(0, -1)
            let localDistance = min(distance, 1.25)
            let nearCamera = SIMD2<Float>(cameraLocal.x, cameraLocal.z)
                + (direction * localDistance)
            let localTarget = SIMD4<Float>(
                min(max(nearCamera.x, plane.center.x - halfWidth), plane.center.x + halfWidth),
                plane.center.y,
                min(max(nearCamera.y, plane.center.z - halfDepth), plane.center.z + halfDepth),
                1
            )
            return simd_mul(plane.transform, localTarget)
        }

        private func horizontalDistance(
            _ lhs: SIMD4<Float>,
            _ rhs: SIMD4<Float>
        ) -> Float {
            hypot(lhs.x - rhs.x, lhs.z - rhs.z)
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
            curiousNode.removeAction(forKey: "handTrainingNibble")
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
            guard let sheepContainer else { return nil }

            let cameraPosition = cameraTransform.columns.3
            let inversePlaneTransform = simd_inverse(plane.transform)
            let cameraLocal = simd_mul(inversePlaneTransform, cameraPosition)
            let sheepWorldPosition = sheepContainer.presentation
                .simdWorldTransform.columns.3
            let sheepLocal = simd_mul(
                inversePlaneTransform,
                sheepWorldPosition
            )
            let center = plane.center
            let direction = SIMD2<Float>(
                cameraLocal.x - sheepLocal.x,
                cameraLocal.z - sheepLocal.z
            )
            let distance = simd_length(direction)
            guard distance > 0.001 else { return nil }

            let normalizedDirection = direction / distance
            let desiredTravel = max(0, distance - 0.34)
            let unclampedTarget = SIMD2<Float>(sheepLocal.x, sheepLocal.z)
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
            let outward = SCNAction.rotateBy(
                x: 0, y: isYangpakaModel ? 0 : angle,
                z: isYangpakaModel ? angle : 0, duration: 0.13
            )
            let inward = SCNAction.rotateBy(
                x: 0, y: isYangpakaModel ? 0 : -angle,
                z: isYangpakaModel ? -angle : 0, duration: 0.13
            )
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
}
