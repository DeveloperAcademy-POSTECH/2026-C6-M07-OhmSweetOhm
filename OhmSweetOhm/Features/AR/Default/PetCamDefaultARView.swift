import SwiftUI
import SwiftData

struct PetCamDefaultARView: View {
    @AppStorage(OSOAppPreferences.arGuidebookSeenKey) private var hasSeenGuidebook = false
    @Environment(\.modelContext) private var modelContext
    @ObservedObject var viewModel: PetCamDefaultARViewModel
    @ObservedObject var audioViewModel: PetCamAudioViewModel
    @State private var showRescueHint = false
    @State private var rescueHintTask: Task<Void, Never>?
    @State private var isTrainingSnackDragging = false
    @State private var isOnboardingSnackDragging = false
    @State private var isTrainingSnackPulsing = false
    @State private var trainingSnackPulseTask: Task<Void, Never>?
    @State private var voiceAttemptSucceeded = false
    @State private var callFailureCount = 0
    @State private var handCommandFailureCount = 0
    @State private var shouldSuggestWalkAfterCall = false
    let sheepFaceScreenPoint: CGPoint?
    let trainingSnackPokeEventID: Int

    let onHomeTapped: () -> Void
    let onStartWalk: () -> Void
    let onSnackDragChanged: (CGPoint?) -> Void

    var body: some View {
        arContent
        .animation(.easeInOut(duration: 0.2), value: audioViewModel.microphoneState)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.isWalkConfirmationPresented
        )
        .animation(.easeInOut(duration: 0.25), value: viewModel.onboardingStep)
        .animation(.easeInOut(duration: 0.3), value: viewModel.isARSpaceReady)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isGuidebookPresented)
        .animation(
            .spring(response: 0.34, dampingFraction: 0.82),
            value: viewModel.isTrainingMenuPresented
        )
        .onChange(of: audioViewModel.microphoneState) { oldState, state in
            viewModel.microphoneStateDidChange(state)
            if state == .listening {
                voiceAttemptSucceeded = false
                viewModel.hideHintBook()
            } else if oldState == .analyzing, state == .idle {
                handleCompletedVoiceAttempt()
            }
        }
        .onAppear {
            viewModel.configureTrainingStorage(modelContext)
            presentFirstGuidebookIfNeeded()
            audioViewModel.setYampacaCallTriggerEnabled(
                viewModel.handCommandTrainingStage == .idle
            )
            audioViewModel.setWalkTriggerEnabled(
                viewModel.handCommandTrainingStage == .idle
            )
            audioViewModel.setHandCommandTriggerEnabled(
                viewModel.handCommandTrainingStage == .waitingForCommand
            )
        }
        .onChange(of: viewModel.isARSpaceReady) { _, isReady in
            if isReady { presentFirstGuidebookIfNeeded() }
        }
        .onDisappear {
            rescueHintTask?.cancel()
            trainingSnackPulseTask?.cancel()
            audioViewModel.endPushToTalk()
            onSnackDragChanged(nil)
            audioViewModel.setHandCommandTriggerEnabled(false)
        }
        .onChange(of: viewModel.handCommandTrainingStage) { _, stage in
            audioViewModel.setYampacaCallTriggerEnabled(stage == .idle)
            audioViewModel.setWalkTriggerEnabled(stage == .idle)
            audioViewModel.setHandCommandTriggerEnabled(stage == .waitingForCommand)
            if stage == .pawOffered {
                voiceAttemptSucceeded = true
                handCommandFailureCount = 0
                audioViewModel.endPushToTalk()
                onSnackDragChanged(nil)
                isTrainingSnackDragging = false
            }
            if stage == .rewarded {
                audioViewModel.playSnackEatingSound()
            }
            if stage == .idle {
                handCommandFailureCount = 0
            }
        }
        .onChange(of: audioViewModel.isHandCommandHeard) { _, isHeard in
            guard isHeard else { return }
            viewModel.handCommandWasHeard()
            audioViewModel.consumeHandCommand()
        }
        .onChange(of: trainingSnackPokeEventID) { _, _ in
            guard viewModel.handCommandTrainingStage == .waitingForCommand,
                  isTrainingSnackDragging else { return }
            trainingSnackPulseTask?.cancel()
            withAnimation(.easeOut(duration: 0.09)) {
                isTrainingSnackPulsing = true
            }
            trainingSnackPulseTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.2, dampingFraction: 0.55)) {
                    isTrainingSnackPulsing = false
                }
            }
        }
        .onChange(of: viewModel.handCommandRequestID) { _, _ in
            audioViewModel.playHandRequestSound()
        }
        .onChange(of: viewModel.isWaitingForCallFallRescue) { _, isWaiting in
            rescueHintTask?.cancel()
            showRescueHint = false
            guard isWaiting else { return }
            rescueHintTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled,
                      viewModel.isWaitingForCallFallRescue else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    showRescueHint = true
                }
            }
        }
        .onChange(of: audioViewModel.isYampacaCalled) { _, isCalled in
            guard isCalled else { return }
            voiceAttemptSucceeded = true
            callFailureCount = 0
            shouldSuggestWalkAfterCall = viewModel.onboardingStep == .hidden
            viewModel.hideHintBook()
            audioViewModel.playYampacaCallApproachSound()
            viewModel.yampacaWasCalled()
            audioViewModel.consumeYampacaCall()
        }
        .onChange(of: audioViewModel.isWalkRequested) { _, isRequested in
            guard isRequested else { return }
            voiceAttemptSucceeded = true
            viewModel.hideHintBook()
            viewModel.presentWalkConfirmation()
            audioViewModel.consumeWalkRequest()
        }
        .onChange(of: viewModel.onboardingStep) { _, step in
            guard step == .hidden else {
                viewModel.hideHintBook()
                return
            }
            viewModel.scheduleHintBook(.microphoneCall, after: 1, duration: 4)
        }
        .onChange(of: viewModel.isSheepCloseUp) { _, isCloseUp in
            guard !isCloseUp,
                  shouldSuggestWalkAfterCall,
                  viewModel.onboardingStep == .hidden,
                  viewModel.handCommandTrainingStage == .idle else { return }
            shouldSuggestWalkAfterCall = false
            viewModel.scheduleHintBook(.startWalkVoice, after: 0.8, duration: 4)
        }
    }

    private var arContent: some View {
        ZStack {
            if viewModel.handCommandTrainingStage == .idle {
                PetCamDefaultControlsView(
                selectedSnack: $viewModel.selectedSnack,
                microphoneState: audioViewModel.microphoneState,
                transcript: audioViewModel.displayedText,
                isHandTrainingActive: false,
                onHomeTapped: onHomeTapped,
                onTrainingTapped: toggleTrainingMenu,
                onHelpTapped: viewModel.presentGuidebook,
                onBeginPushToTalk: beginPushToTalk,
                onEndPushToTalk: endPushToTalk,
                onSnackDropped: handleSnackDropped,
                onSnackDragChanged: handleSnackDragChanged,
                isSnackAvailable: isSnackAvailable,
                isMicrophoneAvailable: isMicrophoneAvailable,
                onSnackSelected: handleSnackSelected
            )
            .opacity(viewModel.isARSpaceReady ? 1 : 0)
            .allowsHitTesting(viewModel.isARSpaceReady)
            .accessibilityHidden(!viewModel.isARSpaceReady)
                .zIndex(viewModel.onboardingStep.isActive ? 21 : 2)
            } else if viewModel.handCommandTrainingStage != .intro,
                      viewModel.isARSpaceReady {
                handCommandTrainingControls
                    .zIndex(2)
            }

            handCommandSnackOverlay
            handCommandFallbackButton

            if let hintBook = viewModel.hintBook,
               viewModel.isARSpaceReady,
               !viewModel.onboardingStep.isActive,
               !viewModel.isWalkConfirmationPresented,
               !viewModel.isGuidebookPresented,
               !viewModel.isTrainingMenuPresented,
               viewModel.handCommandTrainingStage != .intro {
                OSOHintBookOverlay(kind: hintBook)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(9)
            }

            if viewModel.isWaitingForCallFallRescue,
               showRescueHint,
               let sheepFaceScreenPoint {
                GeometryReader { geometry in
                    HStack(spacing: 7) {
                        Image(systemName: "hand.draw.fill")
                        Image(systemName: "arrow.up")
                        Text("화면을 위로 끌어올려줘")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(OSOColors.Orange.main, in: Capsule())
                    .position(
                        x: min(max(sheepFaceScreenPoint.x, 80), geometry.size.width - 80),
                        y: min(max(sheepFaceScreenPoint.y - 92, 80), geometry.size.height - 80)
                    )
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .zIndex(6)
            }

#if DEBUG
            if viewModel.isARSpaceReady,
               !viewModel.isWalkConfirmationPresented,
               viewModel.handCommandTrainingStage == .idle {
                debugYampacaButton
            }

            if viewModel.isARSpaceReady,
               viewModel.handCommandTrainingStage == .waitingForCommand {
                debugHandCommandButton
            }

            if viewModel.isARSpaceReady,
               !viewModel.isWalkConfirmationPresented,
               !viewModel.onboardingStep.isActive,
               viewModel.handCommandTrainingStage == .idle {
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
               viewModel.isARSpaceReady,
               viewModel.onboardingStep.showsMicrophoneOverlay {
                PetCamMicrophoneGuideOverlay(
                    message: viewModel.onboardingStep.microphoneMessage,
                    isDimmed: viewModel.onboardingStep.dimsMicrophoneOverlay,
                    showsYampacaButton: viewModel.onboardingStep == .microphoneCalling,
                    onYampacaTapped: callYampaca
                )
                .transition(.opacity)
                .zIndex(20)
            }

            if !viewModel.isWalkConfirmationPresented,
               viewModel.isARSpaceReady,
               viewModel.onboardingStep == .snackDrag {
                PetCamSnackGuideOverlay(
                    isDragging: isOnboardingSnackDragging,
                    hasDeliveredSnack: viewModel.isSheepEating
                )
                .transition(.opacity)
                .zIndex(20)
            }

            if !viewModel.isWalkConfirmationPresented,
               viewModel.isARSpaceReady,
               viewModel.onboardingStep == .snackSelection {
                PetCamSnackSelectionGuideOverlay()
                .transition(.opacity)
                .zIndex(20)
            }

            if viewModel.isGuidebookPresented {
                PetCamGuidebookOverlay(
                    onDismissTapped: {
                        hasSeenGuidebook = true
                        viewModel.dismissGuidebook()
                    },
                    onReplay: {
                        hasSeenGuidebook = true
                        viewModel.replayOnboarding()
                    }
                )
                .transition(.opacity)
                .zIndex(30)
            }

            if viewModel.handCommandTrainingStage == .intro {
                PetCamHandTrainingIntroOverlay(
                    monthlyTrainingCount: viewModel.monthlyHandTrainingCount,
                    onStartTapped: viewModel.beginHandCommandTutorial,
                    onDismissTapped: exitHandCommandTraining
                )
                .zIndex(40)
            }
        }
    }

    private var handCommandTrainingControls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: exitHandCommandTraining) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .background(OSOColors.Background.icon, in: Circle())
                }
                .accessibilityLabel("손 내밀기 훈련 나가기")

                Text("손 내밀기 훈련")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .background(.regularMaterial, in: Capsule())

                Spacer()
            }

            Spacer()

            VStack(spacing: 12) {
                Text(handCommandTrainingMessage)
                    .font(.system(size: 17, weight: .semibold))
                    .multilineTextAlignment(.center)

                if viewModel.handCommandTrainingStage == .waitingForCommand {
                    Label(
                        audioViewModel.microphoneState == .listening
                            ? "듣고 있어요" : "간식을 든 채 ‘손’이라고 말해요",
                        systemImage: "waveform"
                    )
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(OSOColors.Orange.main)
                }

                PetCamSnackIcon(
                    assetName: viewModel.selectedSnack.assetName,
                    isSelected: isTrainingSnackDragging
                )
                .opacity(isTrainingSnackDragging ? 0.15 : 1)
                .frame(width: 90, height: 90)
                .contentShape(Rectangle())
                .gesture(handTrainingSnackGesture)
                .accessibilityLabel("훈련용 간식")
                .accessibilityHint("간식을 누른 채 양파카 쪽으로 끌고 ‘손’이라고 말하세요")
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26))
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }

    private var handCommandTrainingMessage: String {
        switch viewModel.handCommandTrainingStage {
        case .waitingForSnack:
            "간식을 꾹 눌러 양파카에게 내밀어보세요"
        case .waitingForCommand:
            "양파카가 간식을 보고 있어요"
        case .pawOffered:
            "양파카가 손을 내밀었어요!"
        case .rewarded:
            "잘했어! 간식으로 칭찬해요"
        case .idle, .intro:
            ""
        }
    }

    private var handTrainingSnackGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard viewModel.handCommandTrainingStage == .waitingForSnack
                        || viewModel.handCommandTrainingStage == .waitingForCommand else { return }
                if !isTrainingSnackDragging {
                    isTrainingSnackDragging = true
                    if audioViewModel.microphoneState == .analyzing {
                        audioViewModel.resetInteraction()
                    }
                    audioViewModel.setYampacaCallTriggerEnabled(false)
                    audioViewModel.setWalkTriggerEnabled(false)
                    audioViewModel.setHandCommandTriggerEnabled(true)
                    audioViewModel.beginPushToTalk()
                }
                viewModel.updateHandTrainingSnackDrag(at: value.location)
                onSnackDragChanged(CGPoint(
                    x: value.location.x + 62,
                    y: value.location.y + 48
                ))
            }
            .onEnded { _ in
                guard isTrainingSnackDragging else { return }
                audioViewModel.endPushToTalk()
                onSnackDragChanged(nil)
                isTrainingSnackDragging = false
                viewModel.endHandTrainingSnackDrag()
            }
    }

    private func exitHandCommandTraining() {
        audioViewModel.endPushToTalk()
        onSnackDragChanged(nil)
        isTrainingSnackDragging = false
        viewModel.cancelHandCommandTraining()
    }

    @ViewBuilder
    private var handCommandSnackOverlay: some View {
        let stage = viewModel.handCommandTrainingStage
        if let snackPoint = viewModel.handTrainingSnackPoint,
           stage == .waitingForCommand {
            GeometryReader { geometry in
                Image(viewModel.selectedSnack.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 62, height: 62)
                    .scaleEffect(isTrainingSnackPulsing ? 0.84 : 1)
                    .rotationEffect(.degrees(isTrainingSnackPulsing ? 9 : 0))
                    .shadow(color: OSOColors.Orange.main.opacity(0.7), radius: 12)
                    .position(
                        x: min(max(snackPoint.x + 62, 34), geometry.size.width - 34),
                        y: min(max(snackPoint.y + 48, 34), geometry.size.height - 34)
                    )
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .zIndex(5)
        }
    }

    @ViewBuilder
    private var handCommandFallbackButton: some View {
        if viewModel.handCommandTrainingStage == .waitingForCommand,
           (audioViewModel.microphoneState == .error
            || audioViewModel.microphoneState == .disabled) {
            VStack {
                Spacer()
                Button("손") {
                    viewModel.handCommandWasHeard()
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .frame(height: 44)
                .background(OSOColors.Orange.main, in: Capsule())
                .accessibilityLabel("음성 인식 없이 손 훈련 진행")
            }
            .padding(.bottom, 170)
            .zIndex(8)
        }
    }

    private var isSnackAvailable: Bool {
        switch viewModel.onboardingStep {
        case .snackDrag, .snackSelection, .hidden:
            true
        case .microphoneExplanation, .microphonePrompt, .microphoneCalling,
             .sheepGreeting:
            false
        }
    }

    private var isMicrophoneAvailable: Bool {
        switch viewModel.onboardingStep {
        case .microphoneExplanation, .microphonePrompt, .microphoneCalling,
             .hidden:
            true
        case .sheepGreeting, .snackDrag, .snackSelection:
            false
        }
    }

    private func presentFirstGuidebookIfNeeded() {
        guard viewModel.isARSpaceReady, !hasSeenGuidebook else { return }
        viewModel.presentGuidebook()
    }

    private func beginPushToTalk() {
        viewModel.beginMicrophoneGuidePushToTalk()
        if viewModel.onboardingStep == .microphoneCalling
            || viewModel.onboardingStep == .hidden {
            audioViewModel.beginPushToTalk()
        }
    }

    private func endPushToTalk() {
        audioViewModel.endPushToTalk()
    }

    private func handleCompletedVoiceAttempt() {
        guard !voiceAttemptSucceeded,
              viewModel.onboardingStep == .hidden,
              !viewModel.isWalkConfirmationPresented,
              !viewModel.isGuidebookPresented,
              !viewModel.isTrainingMenuPresented,
              !audioViewModel.displayedText
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty else { return }

        if viewModel.handCommandTrainingStage == .waitingForCommand {
            OSOTestEventStore.shared.record("training_failed", outcome: "command_not_understood")
            handCommandFailureCount += 1
            viewModel.presentHintBook(
                handCommandFailureCount == 1
                    ? .unknownTrainingCommand
                    : .retryPawTraining,
                duration: 3
            )
            return
        }

        guard viewModel.handCommandTrainingStage == .idle else { return }
        if audioViewModel.displayedText.contains("산책") {
            OSOTestEventStore.shared.record("voice_attempt_failed", outcome: "walk_command")
            viewModel.presentHintBook(.retryWalkVoice, duration: 4)
        } else {
            OSOTestEventStore.shared.record("voice_attempt_failed", outcome: "name_call")
            callFailureCount += 1
            viewModel.presentHintBook(
                callFailureCount == 1
                    ? .yampacaDidNotUnderstand
                    : .retryCall,
                duration: 3
            )
        }
    }

    private func callYampaca() {
        audioViewModel.endPushToTalk()
        audioViewModel.playYampacaCallApproachSound()
        viewModel.yampacaWasCalled()
    }

    private func handleSnackDropped(at location: CGPoint?) -> Bool {
        guard viewModel.handCommandTrainingStage == .idle else { return false }
        guard viewModel.onboardingStep == .snackDrag
                || viewModel.onboardingStep == .hidden else { return false }
        guard isValidSnackDrop(location) else { return false }
        audioViewModel.playSnackEatingSound()
        viewModel.snackWasDropped()
        return true
    }

    private func handleSnackDragChanged(_ point: CGPoint?) {
        isOnboardingSnackDragging = viewModel.onboardingStep == .snackDrag
            && point != nil
        onSnackDragChanged(point)
    }

    private func handleSnackSelected(_ snack: PetCamSnack) {
        guard viewModel.onboardingStep == .snackSelection else { return }
        viewModel.finishSnackSelectionGuide(with: snack)
    }

    private func isValidSnackDrop(_ location: CGPoint?) -> Bool {
        guard let location else { return true }
        guard let sheepFaceScreenPoint else { return false }
        return hypot(
            location.x - sheepFaceScreenPoint.x,
            location.y - sheepFaceScreenPoint.y
        ) <= 120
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

#if DEBUG
    private var debugHandCommandButton: some View {
        VStack {
            Button("손") {
                viewModel.handCommandWasHeard()
            }
            .font(.footnote.weight(.bold))
            .foregroundStyle(OSOColors.Icon.onAccent)
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background(OSOColors.Orange.main, in: Capsule())
            .accessibilityLabel("디버그 손 명령")

            Spacer()
        }
        .padding(.top, 70)
        .zIndex(25)
    }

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

            Spacer()
        }
        .padding(.leading, 20)
        .padding(.top, 136)
        .zIndex(5)
    }
#endif
}
