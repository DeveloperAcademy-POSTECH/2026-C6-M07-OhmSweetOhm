import SwiftUI

struct PetCamBottomControlsView: View {
    @Binding var selectedSnack: PetCamSnack
    @State private var isSnackInteractionActive = false

    let microphoneState: PetCamMicrophoneState
    let transcript: String
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void
    let onSnackDropped: (CGPoint?) -> Bool
    var onSnackDragChanged: (CGPoint?) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .bottom, spacing: 25) {
            Spacer(minLength: 0)

            PetCamTranscriptView(
                text: microphoneState == .listening ? transcript : ""
            )

            VStack(spacing: 16) {
                PetCamSnackButton(
                    selectedSnack: $selectedSnack,
                    isInteractionActive: $isSnackInteractionActive,
                    onSnackDropped: onSnackDropped,
                    onSnackDragChanged: onSnackDragChanged
                )
                .zIndex(2)

                PetCamMicrophoneButton(
                    state: microphoneState,
                    onBeginPushToTalk: onBeginPushToTalk,
                    onEndPushToTalk: onEndPushToTalk
                )
                .opacity(isSnackInteractionActive ? 0 : 1)
                .allowsHitTesting(!isSnackInteractionActive)
                .zIndex(1)
            }
        }
    }
}
