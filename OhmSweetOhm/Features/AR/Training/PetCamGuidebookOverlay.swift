import SwiftUI

struct PetCamGuidebookOverlay: View {
    let onDismissTapped: () -> Void
    var onReplay: () -> Void = {}

    var body: some View {
        ZStack {
            Color.black.opacity(0.70)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("어떤 훈련이 있나요?")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(OSOColors.Text.onColor)

                    VStack(alignment: .leading, spacing: 22) {
                        guideRow(
                            systemName: "play.fill",
                            text: "AR 모드에서는\n훈련을 바로 시작할 수 있어요"
                        )

                        guideRow(
                            systemName: "checkmark.seal.fill",
                            text: "모든 훈련은 양파카의\n실제 몸에서 가능해요"
                        )

                        guideRow(
                            systemName: "xmark",
                            text: "앱에서는\n불가능한 훈련도 있어요"
                        )

                        guideRow(
                            systemName: "arrow.counterclockwise",
                            text: "훈련을 거듭할수록\n양파카가 더 잘해져요"
                        )
                    }
                    .padding(.top, 26)

                    Button("처음 사용 안내 다시 보기", action: onReplay)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.top, 18)
                }
                .padding(.top, 56)
                .padding(.horizontal, 42)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Button(action: onDismissTapped) {
                    Image(systemName: "xmark")
                        .font(.system(size: 21, weight: .regular))
                        .foregroundStyle(OSOColors.Icon.onAccent)
                        .frame(width: 21, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: 44, height: 44)
                .accessibilityLabel("도움말 닫기")
                .padding(.top, 26)
                .padding(.trailing, 24)
            }
            .frame(width: 336, height: 431)
            .background {
                LinearGradient(
                    colors: [
                        OSOColors.Gradient.start,
                        OSOColors.Gradient.end
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipShape(
                RoundedRectangle(cornerRadius: 35, style: .continuous)
            )
            .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
        }
        .accessibilityElement(children: .contain)
    }

    private func guideRow(
        systemName: String,
        text: String
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(OSOColors.Icon.onAccent)
                .frame(width: 28, height: 28)

            Text(text)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(OSOColors.Text.onColor)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    PetCamGuidebookOverlay(onDismissTapped: {})
}
