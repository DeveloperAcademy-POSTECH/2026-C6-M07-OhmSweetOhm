import AudioToolbox
import SwiftUI
import UIKit

struct PetCamView: View {
    let onHomeTapped: () -> Void
    let onGalleryTapped: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var audioViewModel = PetCamAudioViewModel()
    @StateObject private var defaultARViewModel = PetCamDefaultARViewModel()
    @StateObject private var walkViewModel = PetCamWalkViewModel()
    @State private var sheepOffscreenDirection: CGPoint?
    @State private var sheepFaceScreenPoint: CGPoint?
    @State private var snackDragScreenPoint: CGPoint?
    @State private var trainingSnackPokeEventID = 0
    @State private var trainingSnackPokeFeedback = UIImpactFeedbackGenerator(style: .medium)
    @State private var everydayHandInvitationRequestID = 0

    var body: some View {
        ZStack {
            ARCameraView(
                isSheepVisible: defaultARViewModel.isSheepVisible,
                isSheepWalking: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepWalking,
                isSheepCloseUp: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepCloseUp,
                isSheepEating: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepEating,
                sheepCallRequestID: defaultARViewModel.sheepCallRequestID,
                isWalkModeActive: walkViewModel.isActive,
                discoveredMaterial: walkViewModel.latestDiscoveredMaterial,
                discoveryEventID: walkViewModel.discoveryEventID,
                walkSnackFeedEventID: walkViewModel.snackFeedEventID,
                isTrainingMenuPresented: defaultARViewModel.isTrainingMenuPresented,
                isHandCommandTrainingActive: defaultARViewModel.handCommandTrainingStage != .idle,
                handCommandRequestID: defaultARViewModel.handCommandRequestID,
                trainingClapEventID: defaultARViewModel.trainingClapEventID,
                isHandTrainingActive: defaultARViewModel.handTrainingPhase.isActive,
                isHandTrackingEnabled: defaultARViewModel.handTrainingPhase.detectsHand,
                isPettingDetectionEnabled: !walkViewModel.isActive
                    && walkViewModel.result == nil
                    && defaultARViewModel.isARSpaceReady
                    && !defaultARViewModel.onboardingStep.isActive
                    && !defaultARViewModel.isTrainingMenuPresented
                    && !defaultARViewModel.handTrainingPhase.isActive
                    && defaultARViewModel.handCommandTrainingStage == .idle
                    && !audioViewModel.isPushToTalkPressed
                    && audioViewModel.microphoneState != .analyzing,
                handTrainingRequestID: defaultARViewModel.handTrainingRequestID,
                handTrainingApproachRequestID: defaultARViewModel.handTrainingApproachRequestID,
                handHighFiveRequestID: defaultARViewModel.handHighFiveRequestID,
                handTrainingSkill: defaultARViewModel.handTrainingSkill,
                handTrainingRound: defaultARViewModel.handTrainingRound,
                handTrainingHintLevel: defaultARViewModel.handTrainingHintLevel,
                isHandGestureLearned: false,
                everydayHandInvitationRequestID: everydayHandInvitationRequestID,
                handTrackingPoint: defaultARViewModel.handTrackingPoint,
                snackDragScreenPoint: snackDragScreenPoint,
                onSpaceReady: defaultARViewModel.arSpaceDidBecomeReady,
                onTrainingActionTapped: handleTrainingAction,
                onTrainingMenuDismissRequested: defaultARViewModel.dismissTrainingMenu,
                onSheepOffscreenDirectionChanged: { direction in
                    sheepOffscreenDirection = direction
                },
                onSheepFaceScreenPointChanged: { point in
                    sheepFaceScreenPoint = point
                },
                onPettingDetected: handlePettingDetected,
                onCallFallDetected: audioViewModel.playCallFallWhimperSound,
                onCallFallStateChanged: defaultARViewModel.callFallStateChanged,
                onSearchingMotionChanged: { isSearching in
                    if isSearching {
                        audioViewModel.startSearchingSound()
                    } else {
                        audioViewModel.stopSearchingSound()
                    }
                },
                onSnackLove: audioViewModel.playSnackLoveSound,
                onTrainingClap: audioViewModel.playTrainingClapSound,
                onTrainingSnackPoked: {
                    guard defaultARViewModel.handCommandTrainingStage == .waitingForCommand,
                          snackDragScreenPoint != nil else { return }
                    trainingSnackPokeFeedback.impactOccurred(intensity: 0.8)
                    trainingSnackPokeFeedback.prepare()
                    trainingSnackPokeEventID &+= 1
                },
                onHandPresenceChanged: defaultARViewModel.handPresenceChanged,
                onHandSniffStarted: audioViewModel.playHandSniffSound,
                onHandGestureCompleted: defaultARViewModel.completeHandTraining,
                onHandPawRetracted: defaultARViewModel.handPawWasRetracted,
                onHandTrainingApproachCompleted: defaultARViewModel.handTrainingApproachDidComplete,
                onEverydayHandContact: handleEverydayHandContact
            )
            .ignoresSafeArea()

            Color.black.opacity(0.04)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            PetCamListeningGradientView(
                isActive: audioViewModel.isPushToTalkPressed
            )
            .ignoresSafeArea()

            if let sheepOffscreenDirection,
               defaultARViewModel.handCommandTrainingStage != .intro {
                PetCamSheepDirectionHint(direction: sheepOffscreenDirection)
                    .transition(.scale(scale: 0.72).combined(with: .opacity))
                    .zIndex(35)
            }

            if walkViewModel.isActive {
                PetCamWalkView(
                    selectedSnack: $defaultARViewModel.selectedSnack,
                    viewModel: walkViewModel,
                    audioViewModel: audioViewModel,
                    sheepFaceScreenPoint: sheepFaceScreenPoint
                )
                .transition(.opacity)
            } else {
                PetCamDefaultARView(
                    viewModel: defaultARViewModel,
                    audioViewModel: audioViewModel,
                    sheepFaceScreenPoint: sheepFaceScreenPoint,
                    trainingSnackPokeEventID: trainingSnackPokeEventID,
                    onHomeTapped: onHomeTapped,
                    onStartWalk: walkViewModel.start,
                    onSnackDragChanged: handleSnackDragChanged
                )
                .transition(.opacity)
            }

            if let result = walkViewModel.result {
                PetCamWalkResultOverlay(
                    result: result,
                    onOpenGalleryTapped: openGallery,
                    onReturnToARTapped: returnFromWalkResult
                )
                .transition(.opacity)
                .zIndex(40)
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: walkViewModel.isActive)
        .animation(.easeOut(duration: 0.18), value: sheepOffscreenDirection)
        .animation(
            .easeInOut(duration: 1.8),
            value: defaultARViewModel.isSheepCloseUp
        )
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: walkViewModel.result
        )
        .onChange(of: defaultARViewModel.handTrainingPhase) { _, phase in
            switch phase {
            case .observing:
                defaultARViewModel.scheduleHintBook(
                    .teachPaw,
                    after: 0.5,
                    duration: 3.5
                )
            case .success:
                defaultARViewModel.presentHintBook(.rewardSuccess, duration: 2)
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                AudioServicesPlaySystemSound(1104)
            case .mastered:
                defaultARViewModel.presentHintBook(
                    .pawTrainingCompleted,
                    duration: 3
                )
            case .idle:
                defaultARViewModel.hideHintBook()
            case .offering, .tracking, .pawOffered:
                break
            }
        }
        .onChange(of: defaultARViewModel.handTrainingHintLevel) { _, level in
            guard level == 1,
                  defaultARViewModel.handTrainingPhase == .offering else { return }
            defaultARViewModel.presentHintBook(.showHand, duration: 4)
        }
        .onChange(of: walkViewModel.isActive) { _, isActive in
            audioViewModel.setWalkTriggerEnabled(!isActive)
            if !isActive {
                audioViewModel.stopSearchingSound()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                walkViewModel.handleAppActivation()
            } else {
                audioViewModel.stopSearchingSound()
            }
        }
        .onAppear {
            guard scenePhase == .active else { return }
            walkViewModel.handleAppActivation()
        }
        .onDisappear {
            audioViewModel.stop()
            walkViewModel.stop()
        }
    }

    private func handleSnackDragChanged(_ point: CGPoint?) {
        if point != nil, snackDragScreenPoint == nil {
            audioViewModel.playSnackAnticipationSound()
            if defaultARViewModel.handCommandTrainingStage == .waitingForCommand {
                trainingSnackPokeFeedback.prepare()
            }
        }
        snackDragScreenPoint = point
    }

    private func openGallery() {
        walkViewModel.dismissResult()
        onGalleryTapped()
    }

    private func handleTrainingAction(_ action: PetCamTrainingAction) {
        defaultARViewModel.dismissTrainingMenu()

        switch action {
        case .callName:
            audioViewModel.playYampacaCallApproachSound()
            defaultARViewModel.yampacaWasCalled()
        case .walk:
            defaultARViewModel.presentWalkConfirmation()
        case .extendHand:
            defaultARViewModel.startHandCommandTraining()
        case .wink, .turnAround:
            defaultARViewModel.presentUnavailableTrainingHint()
        }
    }

    private func handlePettingDetected() {
        audioViewModel.playPettingHappinessSound()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func handleEverydayHandContact() {
        audioViewModel.playPettingHappinessSound()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func returnFromWalkResult() {
        walkViewModel.dismissResult()
        if defaultARViewModel.hasLearnedHandGesture {
            everydayHandInvitationRequestID &+= 1
        }
    }

}

#Preview {
    PetCamView(
        onHomeTapped: {},
        onGalleryTapped: {}
    )
}
