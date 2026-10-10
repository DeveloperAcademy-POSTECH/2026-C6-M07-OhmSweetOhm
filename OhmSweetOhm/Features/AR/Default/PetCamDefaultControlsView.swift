import SwiftUI

struct PetCamDefaultControlsView: View {
    @Binding var selectedSnack: PetCamSnack

    let microphoneState: PetCamMicrophoneState
    let transcript: String
    let isHandTrainingActive: Bool
    let onHomeTapped: () -> Void
    let onTrainingTapped: () -> Void
    let onHelpTapped: () -> Void
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void
    let onSnackDropped: (CGPoint?) -> Bool
    let onSnackDragChanged: (CGPoint?) -> Void
    let isSnackAvailable: Bool
    let isMicrophoneAvailable: Bool
    let onSnackSelected: (PetCamSnack) -> Void

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(spacing: 16) {
                    PetCamCircularControlButton(
                        systemName: "house.fill",
                        accessibilityLabel: "홈으로 돌아가기",
                        action: onHomeTapped
                    )

                    if !isHandTrainingActive {
                        PetCamCircularControlButton(
                            systemName: "pawprint.fill",
                            accessibilityLabel: "양파카 훈련 메뉴",
                            action: onTrainingTapped
                        )
                    }
                }

                Spacer()

                if !isHandTrainingActive {
                    PetCamCircularControlButton(
                        systemName: "questionmark",
                        accessibilityLabel: "AR 도움말",
                        action: onHelpTapped
                    )
                }
            }

            Spacer()

            if !isHandTrainingActive {
                PetCamBottomControlsView(
                    selectedSnack: $selectedSnack,
                    microphoneState: microphoneState,
                    transcript: transcript,
                    onBeginPushToTalk: onBeginPushToTalk,
                    onEndPushToTalk: onEndPushToTalk,
                    onSnackDropped: onSnackDropped,
                    onSnackDragChanged: onSnackDragChanged,
                    isSnackAvailable: isSnackAvailable,
                    isMicrophoneAvailable: isMicrophoneAvailable,
                    onSnackSelected: onSnackSelected
                )
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }
}
