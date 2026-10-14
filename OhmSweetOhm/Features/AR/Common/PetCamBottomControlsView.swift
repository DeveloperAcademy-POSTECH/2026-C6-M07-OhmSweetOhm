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
    var isSnackAvailable = true
    var isMicrophoneAvailable = true
    var onSnackSelected: ((PetCamSnack) -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 25) {
            PetCamTranscriptView(
                text: microphoneState == .listening ? transcript : ""
            )

            Spacer(minLength: 0)

            // 버튼 간격 
            VStack(spacing: 10) {
                PetCamSnackButton(
                    selectedSnack: $selectedSnack,
                    isInteractionActive: $isSnackInteractionActive,
                    onSnackDropped: onSnackDropped,
                    onSnackDragChanged: onSnackDragChanged,
                    onSnackSelected: onSnackSelected
                )
                .opacity(isSnackAvailable ? 1 : 0.45)
                .allowsHitTesting(isSnackAvailable)
                .accessibilityHidden(!isSnackAvailable)
                .zIndex(2)

                PetCamMicrophoneButton(
                    state: microphoneState,
                    onBeginPushToTalk: onBeginPushToTalk,
                    onEndPushToTalk: onEndPushToTalk
                )
                .opacity(
                    isSnackInteractionActive ? 0
                        : (isMicrophoneAvailable ? 1 : 0.45)
                )
                .allowsHitTesting(isMicrophoneAvailable && !isSnackInteractionActive)
                .accessibilityHidden(!isMicrophoneAvailable)
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
