#if DEBUG
import SwiftUI

// TEMP-ONBOARDING-DEBUG: Remove this file and marked call sites together.
enum OnboardingDebug {
    static let skipHomeGuideKey = "debug.skipHomeOnboardingOnce"
}

struct OnboardingDebugNextButton: View {
    var title = "다음 (디버그)"
    var action: () -> Void
    var body: some View {
        Button(title, action: action)
            .font(.system(size: 14, weight: .bold))
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .accessibilityIdentifier("onboarding-debug-next")
    }
}
#endif
