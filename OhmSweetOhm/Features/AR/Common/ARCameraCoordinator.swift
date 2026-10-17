import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView {
    @MainActor
    final class Coordinator: NSObject {
        var onSessionFailure: (() -> Void)?
        weak var sceneView: ARSCNView?
        var placementTask: Task<Void, Never>?
        var roamingTask: Task<Void, Never>?
        var discoveryTask: Task<Void, Never>?
        var walkFeedingTask: Task<Void, Never>?
        var snackLoveTask: Task<Void, Never>?
        var trainingWaitTask: Task<Void, Never>?
        var trainingBookTimeoutTask: Task<Void, Never>?
        var handTrackingTask: Task<Void, Never>?
        var handPawAttemptTask: Task<Void, Never>?
        var handSniffTask: Task<Void, Never>?
        var everydayInvitationTask: Task<Void, Never>?
        var pettingReactionTask: Task<Void, Never>?
        var callReactionTask: Task<Void, Never>?
        weak var rescuePanRecognizer: UIPanGestureRecognizer?
        var screenTrackingDisplayLink: CADisplayLink?
        let handDetectionQueue = DispatchQueue(
            label: "com.ohmsweetohm.hand-pose",
            qos: .userInitiated
        )
        var sheepContainer: SCNNode?
        var isYangpakaModel = false
        var yangpakaEyeMorpher: SCNMorpher?
        var yangpakaEyeTargets: [String: Int] = [:]
        var yangpakaEyeAnimationStart = CACurrentMediaTime()
        var trainingClapExpressionUntil: CFTimeInterval = 0
        weak var curiousNode: SCNNode?
        var curiousNodeBaseTransform: SCNMatrix4?
        var homeTransform: simd_float4x4?
        var placementPlaneIdentifier: UUID?
        var isPlaced = false
        var isVisibleRequested = true
        var isWalkingRequested = false
        var isCloseUpRequested = false
        var isEatingRequested = false
        var isWalkModeActiveRequested = false
        var isTrainingMenuPresentedRequested = false
        var isHandCommandTrainingActiveRequested = false
        var isHandCommandFocusMoving = false
        var isWaitingAtTrainingMenu = false
        var isHandTrainingActiveRequested = false
        var handTrainingSkill = 0
        var handTrainingRound = 0
        var appliedHandTrainingHintLevel = 0
        var isHandGestureLearnedRequested = false
        var isEverydayInvitationActive = false
        var appliedEverydayHandInvitationRequestID = 0
        var everydayInvitationCooldownUntil = Date.distantPast
        var latestOpenPalmPoint: CGPoint?
        var latestOpenPalmDate = Date.distantPast
        var isHandTrackingRequestedByUI = false
        var isHandTrackingEnabledRequested = false
        var isPettingDetectionEnabledRequested = false
        var isHandDetectionInFlight = false
        var handMissingFrameCount = 0
        var openPalmFrameCount = 0
        var didCompleteHandGesture = false
        var isHandSniffing = false
        var hasSniffedCurrentHand = false
        var isFollowingHand = false
        var isHandFollowMoving = false
        var handFollowReadyAt = Date.distantPast
        var lastHandFollowUpdate = Date.distantPast
        var lastHandFollowTarget: SIMD3<Float>?
        var handFollowMoveID = 0
        var sniffModelStartTransform: SCNMatrix4?
        var sniffHeadStartTransform: SCNMatrix4?
        var lastAppliedHandTrackingPoint: CGPoint?
        var isFollowingSnack = false
        var isHandTrainingSnackPawRaised = false
        var handTrainingSnackPawBaseTransform: SCNMatrix4?
        var latestHandTrainingSnackPoint: CGPoint?
        var lastSnackPursuitDate = Date.distantPast
        var lastSnackTarget: SIMD3<Float>?
        var lastSnackGazePoint: CGPoint?
        var isRoamingWalking = false
        var isSpatiallyMoving = false
        var lastWalkingPosition: SIMD3<Float>?
        var lastWalkingSampleTime: CFTimeInterval?
        var isApproachingCamera = false
        var appliedCloseUp: Bool?
        var appliedEating: Bool?
        var appliedCallRequestID = 0
        var appliedHandTrainingRequestID = 0
        var appliedHandTrainingApproachRequestID = 0
        var appliedHandHighFiveRequestID = 0
        var appliedHandCommandRequestID = 0
        var appliedTrainingClapEventID = 0
        var appliedDiscoveryEventID = 0
        var appliedWalkSnackFeedEventID = 0
        var pendingWalkSnackFeed = false
        var pendingDiscoveredMaterial: OSOWalkMaterial?
        var walkActions: [String: SCNAction] = [:]
        var walkRestOrientations: [String: simd_quatf] = [:]
        var modelBaseTransform: SCNMatrix4?
        var heldMaterialNode: SCNNode?
        var snackLoveNode: SCNNode?
        var trainingBookNode: SCNNode?
        weak var offeredPawNode: SCNNode?
        var offeredPawBaseTransform: SCNMatrix4?
        var onSpaceReady: (() -> Void)?
        var onTrainingActionTapped: ((PetCamTrainingAction) -> Void)?
        var onTrainingMenuDismissRequested: (() -> Void)?
        var onSheepOffscreenDirectionChanged: ((CGPoint?) -> Void)?
        var onSheepFaceScreenPointChanged: ((CGPoint?) -> Void)?
        var onPettingDetected: (() -> Void)?
        var onCallFallDetected: (() -> Void)?
        var onCallFallStateChanged: ((Bool) -> Void)?
        var onSearchingMotionChanged: ((Bool) -> Void)?
        var onSnackLove: (() -> Void)?
        var onTrainingClap: (() -> Void)?
        var onTrainingSnackPoked: (() -> Void)?
        var lastReportedOffscreenDirection: CGPoint?
        var lastReportedFaceScreenPoint: CGPoint?
        var lastPettingHandPoint: CGPoint?
        var pettingTravel: CGFloat = 0
        var pettingNearbyFrameCount = 0
        var pettingCooldownUntil = Date.distantPast
        var isAwaitingCallFallRescue = false
        var rescueTouchStartPoint: CGPoint?
        var rescueSheepStartEulerAngles: SCNVector3?
        var rescueSheepStartPosition: SCNVector3?
        var rescueFallDirection: CGFloat = 1
        var callFallFloorY: Float?
        var onHandPresenceChanged: ((Bool, CGPoint?) -> Void)?
        var onHandSniffStarted: (() -> Void)?
        var onHandGestureCompleted: (() -> Void)?
        var onHandPawRetracted: (() -> Void)?
        var onHandTrainingApproachCompleted: (() -> Void)?
        var onEverydayHandContact: (() -> Void)?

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
            trainingClapEventID: Int,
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
            onSnackLove: @escaping () -> Void,
            onTrainingClap: @escaping () -> Void,
            onTrainingSnackPoked: @escaping () -> Void,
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
            let handCommandTrainingChanged = isHandCommandTrainingActiveRequested
                != isHandCommandTrainingActive
            let receivedHandTrainingRequest = appliedHandTrainingRequestID
                != handTrainingRequestID
            let receivedHandTrainingApproach = appliedHandTrainingApproachRequestID
                != handTrainingApproachRequestID
            let receivedHighFiveRequest = appliedHandHighFiveRequestID
                != handHighFiveRequestID
            let receivedHandCommand = appliedHandCommandRequestID
                != handCommandRequestID
            let receivedTrainingClap = appliedTrainingClapEventID
                != trainingClapEventID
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
            appliedTrainingClapEventID = trainingClapEventID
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
            self.onSnackLove = onSnackLove
            self.onTrainingClap = onTrainingClap
            self.onTrainingSnackPoked = onTrainingSnackPoked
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
            if handCommandTrainingChanged && !isHandCommandTrainingActive {
                isHandCommandFocusMoving = false
                stopRoaming()
            }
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
                !isAwaitingCallFallRescue
                    && (isHandTrackingEnabled || isPettingDetectionEnabled)
            )

            if snackDragScreenPoint != nil, isPlaced, !isWalkModeActive {
                if !isFollowingSnack {
                    stopRoaming()
                    isFollowingSnack = true
                    if !isHandCommandTrainingActive {
                        playSnackExcitement()
                    }
                }
            } else if isFollowingSnack {
                endSnackPursuit(animated: !receivedHandCommand)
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
                if handCommandTrainingChanged, isPlaced {
                    moveSheepToHandCommandFocusPosition()
                } else if !isHandCommandFocusMoving {
                    stopRoaming()
                }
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
            if receivedTrainingClap, isPlaced, isHandCommandTrainingActive {
                playTrainingClap()
            }
            setWalking(
                (isWalkingRequested || isRoamingWalking || isHandSniffing
                    || isHandFollowMoving) && !isEating
            )
            if let snackDragScreenPoint, isFollowingSnack {
                if isHandCommandTrainingActive {
                    followHandTrainingSnack(at: snackDragScreenPoint)
                } else {
                    followSnack(at: snackDragScreenPoint)
                }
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
            onSessionFailure = nil
            onSpaceReady = nil
            onTrainingActionTapped = nil
            onTrainingMenuDismissRequested = nil
            onSheepOffscreenDirectionChanged = nil
            onSheepFaceScreenPointChanged = nil
            onPettingDetected = nil
            onCallFallDetected = nil
            onCallFallStateChanged = nil
            onSearchingMotionChanged = nil
            onSnackLove = nil
            onTrainingClap = nil
            onTrainingSnackPoked = nil
            onHandPresenceChanged = nil
            onHandSniffStarted = nil
            onHandGestureCompleted = nil
            onHandPawRetracted = nil
            onHandTrainingApproachCompleted = nil
            onEverydayHandContact = nil
            placementTask?.cancel()
            roamingTask?.cancel()
            discoveryTask?.cancel()
            walkFeedingTask?.cancel()
            snackLoveTask?.cancel()
            trainingWaitTask?.cancel()
            trainingBookTimeoutTask?.cancel()
            handTrackingTask?.cancel()
            handPawAttemptTask?.cancel()
            handSniffTask?.cancel()
            everydayInvitationTask?.cancel()
            pettingReactionTask?.cancel()
            callReactionTask?.cancel()
            isAwaitingCallFallRescue = false
            rescuePanRecognizer?.isEnabled = false
            screenTrackingDisplayLink?.invalidate()
            screenTrackingDisplayLink = nil
            isSpatiallyMoving = false
            lastWalkingPosition = nil
            lastWalkingSampleTime = nil
            heldMaterialNode?.removeFromParentNode()
            snackLoveNode?.removeFromParentNode()
            trainingBookNode?.removeFromParentNode()
            sheepContainer?.removeAllActions()
            sheepContainer?.removeFromParentNode()
        }
    }
}

// ARKit invokes delegates off the main thread; UI recovery is isolated here.
extension ARCameraView.Coordinator: ARSessionDelegate {
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            OSOTestEventStore.shared.record("ar_session_failed", outcome: "session_error")
            self?.onSessionFailure?()
        }
    }
    nonisolated func sessionInterruptionEnded(_ session: ARSession) {
        Task { @MainActor [weak self] in
            OSOTestEventStore.shared.record("ar_session_interrupted", outcome: "recovery_needed")
            self?.onSessionFailure?()
        }
    }
}
