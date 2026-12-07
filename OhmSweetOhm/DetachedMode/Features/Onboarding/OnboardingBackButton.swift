import SwiftUI

/// Reuses the same circular back control as the home collection screen.
struct OnboardingBackButton: View {
    var identifier = "onboarding-back"
    let action: () -> Void
    var body: some View {
        PageIconButton(symbol: "chevron.left", label: "이전 이야기로 돌아가기",
            identifier: identifier, fill: Palette.setting.opacity(0.5), action: action)
            .foregroundStyle(Palette.navigationIcon)
    }
}
