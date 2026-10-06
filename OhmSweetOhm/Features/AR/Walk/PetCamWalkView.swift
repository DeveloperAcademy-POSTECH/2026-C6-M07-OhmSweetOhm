import SwiftUI

struct PetCamWalkView: View {
    @Binding var selectedSnack: PetCamSnack
    @ObservedObject var viewModel: PetCamWalkViewModel
    @ObservedObject var audioViewModel: PetCamAudioViewModel

    var body: some View {
        ZStack {
            PetCamWalkControlsView(
                selectedSnack: $selectedSnack,
                microphoneState: audioViewModel.microphoneState,
                transcript: audioViewModel.displayedText,
                onWalkEndTapped: viewModel.presentEndConfirmation,
                onBeginPushToTalk: audioViewModel.beginPushToTalk,
                onEndPushToTalk: audioViewModel.endPushToTalk,
                onSnackDropped: viewModel.snackWasDropped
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
    }

    private func finishWalk() {
        audioViewModel.resetInteraction()
        viewModel.finish()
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
