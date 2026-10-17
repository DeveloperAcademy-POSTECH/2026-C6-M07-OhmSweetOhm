import ARKit
import SceneKit
import SwiftUI
import UIKit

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
    let trainingClapEventID: Int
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
    let onSessionFailure: () -> Void
    let onTrainingActionTapped: (PetCamTrainingAction) -> Void
    let onTrainingMenuDismissRequested: () -> Void
    let onSheepOffscreenDirectionChanged: (CGPoint?) -> Void
    let onSheepFaceScreenPointChanged: (CGPoint?) -> Void
    let onPettingDetected: () -> Void
    let onCallFallDetected: () -> Void
    let onCallFallStateChanged: (Bool) -> Void
    let onSearchingMotionChanged: (Bool) -> Void
    let onSnackLove: () -> Void
    let onTrainingClap: () -> Void
    let onTrainingSnackPoked: () -> Void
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

        context.coordinator.onSessionFailure = onSessionFailure
        sceneView.session.delegate = context.coordinator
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
            trainingClapEventID: trainingClapEventID,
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
            onSnackLove: onSnackLove,
            onTrainingClap: onTrainingClap,
            onTrainingSnackPoked: onTrainingSnackPoked,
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
            trainingClapEventID: trainingClapEventID,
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
            onSnackLove: onSnackLove,
            onTrainingClap: onTrainingClap,
            onTrainingSnackPoked: onTrainingSnackPoked,
            onHandPresenceChanged: onHandPresenceChanged,
            onHandSniffStarted: onHandSniffStarted,
            onHandGestureCompleted: onHandGestureCompleted,
            onHandPawRetracted: onHandPawRetracted,
            onHandTrainingApproachCompleted: onHandTrainingApproachCompleted,
            onEverydayHandContact: onEverydayHandContact
        )
    }

    static func dismantleUIView(_ uiView: ARSCNView, coordinator: Coordinator) {
        uiView.session.delegate = nil
        coordinator.stop()
        uiView.session.pause()
    }

}
