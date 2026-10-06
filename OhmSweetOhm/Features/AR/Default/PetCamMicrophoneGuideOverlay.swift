import SwiftUI

struct PetCamMicrophoneGuideOverlay: View {
    let message: String?
    let isDimmed: Bool
    let showsYampacaButton: Bool
    let microphoneState: PetCamMicrophoneState
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void
    let onYampacaTapped: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(isDimmed ? 0.70 : 0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            VStack {
                Spacer()

                HStack(alignment: .center, spacing: 25) {
                    Spacer(minLength: 0)

                    if let message {
                        Text(message)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(OSOColors.Text.onColor)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if showsYampacaButton {
                        Button("양파카", action: onYampacaTapped)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(OSOColors.Text.onColor)
                            .padding(.horizontal, 24)
                            .frame(height: 54)
                            .background(OSOColors.Orange.main, in: Capsule())
                            .accessibilityHint("양파카를 불러 가까이 오게 합니다")
                    } else {
                        PetCamMicrophoneButton(
                            state: microphoneState,
                            onBeginPushToTalk: onBeginPushToTalk,
                            onEndPushToTalk: onEndPushToTalk
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .animation(.easeInOut(duration: 0.25), value: isDimmed)
        .accessibilityElement(children: .contain)
    }
}
