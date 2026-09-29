import SwiftUI

struct OSOHomeTopMenuView: View {
    let onBookTapped: () -> Void
    let onSettingsTapped: () -> Void

    var body: some View {
        HStack(spacing: OSOHomeDesignTokens.topMenuButtonSpacing) {
            menuButton(
                systemImage: "book.closed.fill",
                accessibilityLabel: "책 열기",
                action: onBookTapped
            )

            menuButton(
                systemImage: "gearshape.fill",
                accessibilityLabel: "설정 열기",
                action: onSettingsTapped
            )
        }
    }

    private func menuButton(
        systemImage: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(OSOColors.Text.accent)
                .frame(
                    width: OSOHomeDesignTokens.topMenuButtonSize,
                    height: OSOHomeDesignTokens.topMenuButtonSize
                )
                .background(
                    OSOColors.Background.icon,
                    in: Circle()
                )
                .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }
}

#Preview {
    ZStack {
        OSOColors.Orange.main
        OSOHomeTopMenuView(onBookTapped: {}, onSettingsTapped: {})
    }
}
