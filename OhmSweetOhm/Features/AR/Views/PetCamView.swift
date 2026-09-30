import SwiftUI

struct PetCamView: View {
    let onHomeTapped: () -> Void

    @StateObject private var viewModel = PetCamViewModel()

    var body: some View {
        ZStack {
            ARCameraView()
                .ignoresSafeArea()

            Color.black.opacity(0.04)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            PetCamListeningGradientView(isListening: viewModel.isListening)

            PetCamControlsView(
                isWalkModeActive: viewModel.isWalkModeActive,
                microphoneState: viewModel.microphoneState,
                transcript: viewModel.displayedText,
                onHomeTapped: onHomeTapped,
                onWalkEndTapped: viewModel.presentWalkEndConfirmation,
                onBeginPushToTalk: viewModel.beginPushToTalk,
                onEndPushToTalk: viewModel.endPushToTalk
            )

            if viewModel.isWalkConfirmationPresented {
                PetCamWalkStartOverlay(
                    onStartTapped: viewModel.startWalkMode,
                    onDismissTapped: viewModel.dismissWalkConfirmation
                )
                .transition(.opacity)
                .zIndex(10)
            }

            if viewModel.isWalkEndConfirmationPresented {
                PetCamWalkEndOverlay(
                    onFinishTapped: viewModel.finishWalk,
                    onContinueTapped: viewModel.dismissWalkEndConfirmation
                )
                .transition(.opacity)
                .zIndex(10)
            }

            if let walkResult = viewModel.walkResult {
                PetCamWalkResultOverlay(
                    result: walkResult,
                    onReturnToARTapped: viewModel.dismissWalkResult
                )
                .transition(.opacity)
                .zIndex(11)
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: viewModel.microphoneState)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isWalkModeActive)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.isWalkConfirmationPresented
        )
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.isWalkEndConfirmationPresented
        )
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: viewModel.walkResult
        )
        .onDisappear {
            viewModel.stop()
        }
    }
}

#Preview {
    PetCamView(onHomeTapped: {})
}
