import SwiftUI

struct OSOHomeGuideBookOverlay: View {
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black
                .opacity(OSOHomeDesignTokens.guideOverlayOpacity)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { }

            guideBook
        }
        .accessibilityAddTraits(.isModal)
    }

    private var guideBook: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(
                cornerRadius: OSOHomeDesignTokens.guideBookCornerRadius,
                style: .continuous
            )
            .fill(
                LinearGradient(
                    colors: [
                        OSOColors.Gradient.start,
                        OSOColors.Gradient.end
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            guideContent

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(
                        .system(
                            size: OSOHomeDesignTokens.guideBookCloseIconSize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(OSOColors.Text.onColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 22)
            .padding(.trailing, 22)
            .accessibilityLabel("가이드북 닫기")
        }
        .frame(
            width: OSOHomeDesignTokens.guideBookWidth,
            height: OSOHomeDesignTokens.guideBookHeight
        )
    }

    private var guideContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                Text("양파카와\n친해지는 법")
                    .font(
                        .system(
                            size: OSOHomeDesignTokens.guideBookTitleSize,
                            weight: .bold
                        )
                    )
                    .lineSpacing(2)

                Image(systemName: "book.closed")
                    .font(.system(size: 25, weight: .regular))
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
            }
            .padding(.bottom, 42)

            VStack(alignment: .leading, spacing: 22) {
                guideRow(
                    systemImage: "hand.draw.fill",
                    text: "화면을 좌우로 움직여\n방을 둘러보세요"
                )
                guideRow(
                    systemImage: "hand.tap.fill",
                    text: "양파카를 가볍게 터치해\n불러보세요"
                )
                guideRow(
                    systemImage: "door.left.hand.open",
                    text: "방 오른쪽 끝의 문에서\n밖으로 나가요"
                )
                guideRow(
                    systemImage: "archivebox.fill",
                    text: "양파카는 모래를 모아\n매일 무언가를 만들어요"
                )
            }
        }
        .foregroundStyle(OSOColors.Text.onColor)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 58)
        .padding(.leading, 40)
        .padding(.trailing, 30)
    }

    private func guideRow(systemImage: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Image(systemName: systemImage)
                .font(.system(size: 23, weight: .regular))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            Text(text)
                .font(.body)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.replacingOccurrences(of: "\n", with: " "))
    }
}

#Preview {
    OSOHomeGuideBookOverlay(onDismiss: {})
}
