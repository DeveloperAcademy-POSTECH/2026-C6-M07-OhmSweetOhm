import SwiftUI

struct OSOHintBookView: View {
    let systemImage: String
    let message: String
    let symbolOffsetX: CGFloat

    init(
        systemImage: String,
        message: String,
        symbolOffsetX: CGFloat = 0
    ) {
        self.systemImage = systemImage
        self.message = message
        self.symbolOffsetX = symbolOffsetX
    }

    var body: some View {
        HStack(spacing: OSOHintBookDesignTokens.contentSpacing) {
            Image(systemName: systemImage)
                .font(
                    .system(
                        size: OSOHintBookDesignTokens.symbolSize,
                        weight: .medium
                    )
                )
                .offset(x: symbolOffsetX)

            Text(message)
                .font(
                    .system(
                        size: OSOHintBookDesignTokens.textSize,
                        weight: .semibold
                    )
                )
                .lineLimit(1)
        }
        .foregroundStyle(OSOColors.Text.primary)
        .padding(.horizontal, OSOHintBookDesignTokens.horizontalPadding)
        .padding(.vertical, OSOHintBookDesignTokens.verticalPadding)
        .frame(height: OSOHintBookDesignTokens.height)
        .fixedSize(horizontal: true, vertical: false)
        .background(
            OSOColors.Background.hint,
            in: RoundedRectangle(
                cornerRadius: OSOHintBookDesignTokens.cornerRadius,
                style: .continuous
            )
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOHintBookView(
            systemImage: "mic.fill",
            message: "마이크를 누르고 양파카를 불러보세요"
        )
    }
}
