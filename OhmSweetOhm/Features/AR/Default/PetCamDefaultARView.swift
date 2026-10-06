import SwiftUI
import SwiftData

struct PetCamDefaultARView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject var viewModel: PetCamDefaultARViewModel
    @ObservedObject var audioViewModel: PetCamAudioViewModel

    let onHomeTapped: () -> Void
    let onStartWalk: () -> Void

    @State private var selectedTrainingAction: PetCamTrainingAction?

    var body: some View {
        ZStack {
            PetCamDefaultControlsView(
                selectedSnack: $viewModel.selectedSnack,
                microphoneState: audioViewModel.microphoneState,
                transcript: audioViewModel.displayedText,
                onHomeTapped: onHomeTapped,
                onTrainingTapped: toggleTrainingMenu,
                onHelpTapped: viewModel.presentGuidebook,
                onBeginPushToTalk: beginPushToTalk,
                onEndPushToTalk: endPushToTalk,
                onSnackDropped: viewModel.snackWasDropped
            )
            .allowsHitTesting(!viewModel.onboardingStep.isActive)
            .accessibilityHidden(viewModel.onboardingStep.isActive)
            .zIndex(2)

            if !viewModel.isWalkConfirmationPresented,
               !viewModel.onboardingStep.isActive,
               viewModel.isTrainingMenuPresented {
                PetCamTrainingMenuOverlay(
                    selectedAction: selectedTrainingAction,
                    onActionTapped: selectTrainingAction,
                    onDismissTapped: dismissTrainingMenu
                )
                .zIndex(6)
            }

            if viewModel.handTrainingPhase.isActive {
                PetCamHandTrainingOverlay(
                    phase: viewModel.handTrainingPhase,
                    handPoint: viewModel.handTrackingPoint
                )
                .zIndex(7)
            }

            if viewModel.isHandTrainingIntroPresented {
                PetCamHandTrainingIntroOverlay(
                    monthlyTrainingCount: viewModel.monthlyHandTrainingCount,
                    onStartTapped: viewModel.beginHandTrainingTutorial,
                    onDismissTapped: viewModel.dismissHandTrainingIntro
                )
                .zIndex(15)
            }

#if DEBUG
            if !viewModel.isWalkConfirmationPresented {
                debugYampacaButton
            }

            if !viewModel.isWalkConfirmationPresented,
               !viewModel.onboardingStep.isActive {
                debugWalkButton
            }
#endif

            if viewModel.isWalkConfirmationPresented {
                PetCamWalkStartOverlay(
                    onStartTapped: startWalk,
                    onDismissTapped: viewModel.dismissWalkConfirmation
                )
                .transition(.opacity)
                .zIndex(10)
            }

            if !viewModel.isWalkConfirmationPresented,
               viewModel.onboardingStep.showsMicrophoneOverlay {
                PetCamMicrophoneGuideOverlay(
                    message: viewModel.onboardingStep.microphoneMessage,
                    isDimmed: viewModel.onboardingStep.dimsMicrophoneOverlay,
                    showsYampacaButton: viewModel.onboardingStep == .microphoneCalling,
                    microphoneState: audioViewModel.microphoneState,
                    onBeginPushToTalk: beginPushToTalk,
                    onEndPushToTalk: endPushToTalk,
                    onYampacaTapped: callYampaca
                )
                .transition(.opacity)
                .zIndex(20)
            }

            if !viewModel.isWalkConfirmationPresented,
               viewModel.onboardingStep == .snackDrag {
                PetCamSnackGuideOverlay(
                    onSnackDropped: viewModel.finishSnackDragGuide
                )
                .transition(.opacity)
                .zIndex(20)
            }

            if !viewModel.isWalkConfirmationPresented,
               viewModel.onboardingStep == .snackSelection {
                PetCamSnackSelectionGuideOverlay(
                    selectedSnack: viewModel.selectedSnack,
                    onSnackSelected: viewModel.finishSnackSelectionGuide
                )
                .transition(.opacity)
                .zIndex(20)
            }

            if viewModel.isGuidebookPresented {
                PetCamGuidebookOverlay(
                    onDismissTapped: viewModel.dismissGuidebook
                )
                .transition(.opacity)
                .zIndex(30)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: audioViewModel.microphoneState)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.isWalkConfirmationPresented
        )
        .animation(.easeInOut(duration: 0.25), value: viewModel.onboardingStep)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isGuidebookPresented)
        .animation(
            .spring(response: 0.34, dampingFraction: 0.82),
            value: viewModel.isTrainingMenuPresented
        )
        .animation(
            .spring(response: 0.38, dampingFraction: 0.86),
            value: viewModel.isHandTrainingIntroPresented
        )
        .onChange(of: audioViewModel.microphoneState) { _, state in
            viewModel.microphoneStateDidChange(state)
        }
        .onAppear {
            viewModel.configureTrainingStorage(modelContext)
        }
        .onChange(of: audioViewModel.isYampacaCalled) { _, isCalled in
            guard isCalled else { return }
            viewModel.yampacaWasCalled()
            audioViewModel.consumeYampacaCall()
        }
        .onChange(of: audioViewModel.isWalkRequested) { _, isRequested in
            guard isRequested else { return }
            viewModel.presentWalkConfirmation()
            audioViewModel.consumeWalkRequest()
        }
    }

    private func beginPushToTalk() {
        let isOnboarding = viewModel.onboardingStep.isActive
        viewModel.beginMicrophoneGuidePushToTalk()

        guard !isOnboarding else { return }
        audioViewModel.beginPushToTalk()
    }

    private func endPushToTalk() {
        audioViewModel.endPushToTalk()
    }

    private func callYampaca() {
        audioViewModel.endPushToTalk()
        viewModel.yampacaWasCalled()
    }

    private func startWalk() {
        viewModel.dismissWalkConfirmation()
        audioViewModel.resetInteraction()
        onStartWalk()
    }

    private func toggleTrainingMenu() {
        withAnimation {
            viewModel.toggleTrainingMenu()
        }
    }

    private func dismissTrainingMenu() {
        withAnimation {
            viewModel.dismissTrainingMenu()
        }
    }

    private func selectTrainingAction(_ action: PetCamTrainingAction) {
        selectedTrainingAction = action
        dismissTrainingMenu()

        switch action {
        case .callName:
            callYampaca()
        case .walk:
            viewModel.presentWalkConfirmation()
        case .extendHand:
            viewModel.presentHandTrainingIntro()
        case .wink, .turnAround:
            break
        }
    }

#if DEBUG
    private var debugYampacaButton: some View {
        VStack {
            Button("양파카 호출", action: callYampaca)
                .font(.footnote.weight(.bold))
                .foregroundStyle(OSOColors.Icon.onAccent)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(OSOColors.Orange.main, in: Capsule())
                .shadow(
                    color: OSOColors.Orange.main.opacity(0.35),
                    radius: 10,
                    y: 4
                )
                .accessibilityLabel("디버그 양파카 호출")

            Spacer()
        }
        .padding(.top, 70)
        .zIndex(25)
    }

    private var debugWalkButton: some View {
        VStack {
            Spacer()

            HStack {
                Button("산책 시작") {
                    audioViewModel.resetInteraction()
                    viewModel.presentWalkConfirmation()
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(OSOColors.Icon.onAccent)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(OSOColors.Orange.main, in: Capsule())
                .shadow(
                    color: OSOColors.Orange.main.opacity(0.35),
                    radius: 10,
                    y: 4
                )
                .accessibilityLabel("디버그 산책 시작")

                Spacer()
            }
        }
        .padding(.leading, 20)
        .padding(.bottom, 42)
        .zIndex(5)
    }
#endif
}
