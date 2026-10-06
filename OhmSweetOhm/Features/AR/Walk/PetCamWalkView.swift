import SwiftUI

struct PetCamWalkView: View {
    @Binding var selectedSnack: PetCamSnack
    @ObservedObject var viewModel: PetCamWalkViewModel
    @ObservedObject var audioViewModel: PetCamAudioViewModel
    let sheepFaceScreenPoint: CGPoint?
    @State private var snackSoundTask: Task<Void, Never>?
    @State private var searchingSoundResumeTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            PetCamWalkControlsView(
                selectedSnack: $selectedSnack,
                microphoneState: audioViewModel.microphoneState,
                transcript: audioViewModel.displayedText,
                onWalkEndTapped: viewModel.presentEndConfirmation,
                onBeginPushToTalk: audioViewModel.beginPushToTalk,
                onEndPushToTalk: audioViewModel.endPushToTalk,
                onSnackDropped: handleSnackDropped
            )

#if DEBUG
            VStack {
                PetCamWalkDebugDurationControls(
                    selectedDuration: viewModel.debugDuration,
                    onSelect: viewModel.setDebugDuration
                )
                Spacer()
            }
            .padding(.top, 16)
            .zIndex(5)
#endif

            if viewModel.isEndConfirmationPresented {
                PetCamWalkEndOverlay(
                    onFinishTapped: finishWalk,
                    onContinueTapped: viewModel.dismissEndConfirmation
                )
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: audioViewModel.microphoneState)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.isEndConfirmationPresented
        )
        .onChange(of: viewModel.discoveryEventID) { oldValue, newValue in
            guard oldValue != newValue, viewModel.isActive else { return }
            pauseSearchingSound(for: 4.5)
            audioViewModel.playDiscoveryCelebrationSound()
        }
        .onChange(of: viewModel.snackFeedEventID) { oldValue, newValue in
            guard oldValue != newValue, viewModel.isActive else { return }
            pauseSearchingSound(for: 4.6)
        }
        .onDisappear {
            snackSoundTask?.cancel()
            searchingSoundResumeTask?.cancel()
            audioViewModel.stopSearchingSound()
        }
    }

    private func finishWalk() {
        snackSoundTask?.cancel()
        searchingSoundResumeTask?.cancel()
        audioViewModel.stopSearchingSound()
        audioViewModel.resetInteraction()
        viewModel.finish()
    }

    private func handleSnackDropped(at location: CGPoint?) -> Bool {
        if let location {
            guard let sheepFaceScreenPoint,
                  hypot(
                      location.x - sheepFaceScreenPoint.x,
                      location.y - sheepFaceScreenPoint.y
                  ) <= 120 else {
                return false
            }
        }

        viewModel.snackWasDropped()
        snackSoundTask?.cancel()
        snackSoundTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, viewModel.isActive else { return }
            audioViewModel.playSnackEatingSound()
        }
        return true
    }

    private func pauseSearchingSound(for seconds: Double) {
        searchingSoundResumeTask?.cancel()
        audioViewModel.stopSearchingSound()
        searchingSoundResumeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, viewModel.isActive else { return }
            audioViewModel.startSearchingSound()
        }
    }
}

#if DEBUG
private struct PetCamWalkDebugDurationControls: View {
    let selectedDuration: PetCamWalkDebugDuration?
    let onSelect: (PetCamWalkDebugDuration) -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text("테스트 산책 시간")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(OSOColors.Text.primary)

            HStack(spacing: 4) {
                ForEach(PetCamWalkDebugDuration.allCases) { duration in
                    Button(duration.title) {
                        onSelect(duration)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        selectedDuration == duration
                            ? OSOColors.Text.onColor
                            : OSOColors.Text.primary
                    )
                    .padding(.horizontal, 9)
                    .frame(minHeight: 32)
                    .background(
                        selectedDuration == duration
                            ? OSOColors.Orange.main
                            : OSOColors.Background.button,
                        in: Capsule()
                    )
                }
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("산책 시간 테스트")
    }
}
#endif
