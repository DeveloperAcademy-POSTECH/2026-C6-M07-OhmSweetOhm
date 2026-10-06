import SwiftUI

struct PetCamWalkControlsView: View {
    @Binding var selectedSnack: PetCamSnack

    let microphoneState: PetCamMicrophoneState
    let transcript: String
    let onWalkEndTapped: () -> Void
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void
    let onSnackDropped: (CGPoint?) -> Bool

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(spacing: 16) {
                    PetCamCircularControlButton(
                        systemName: "xmark",
                        accessibilityLabel: "산책 모드 종료",
                        action: onWalkEndTapped
                    )

                    PetCamCircularTextControlButton(
                        title: "2D",
                        accessibilityLabel: "2D 보기",
                        action: {}
                    )
                }

                Spacer()
            }

            Spacer()

            PetCamBottomControlsView(
                selectedSnack: $selectedSnack,
                microphoneState: microphoneState,
                transcript: transcript,
                onBeginPushToTalk: onBeginPushToTalk,
                onEndPushToTalk: onEndPushToTalk,
                onSnackDropped: onSnackDropped
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }
}
