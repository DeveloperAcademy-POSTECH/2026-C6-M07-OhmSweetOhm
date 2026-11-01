import SwiftUI

/// Reusable guiding text. The parent controls its position and outer spacing.
struct GuidingMessageView: View {
    private let message: LocalizedStringKey
    private let background: Color

    init(_ message: LocalizedStringKey, background: Color = Colors.guidingBackground) {
        self.message = message
        self.background = background
    }

    var body: some View {
        Text(message)
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Colors.Text.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(background, in: Capsule())
            .shadow(color: .black.opacity(0.16), radius: 3, x: 0, y: 4)
    }
}

#Preview {
    VStack(spacing: 24) {
        GuidingMessageView("양파카를 눌러 간식을 줄 수 있어요")
        GuidingMessageView("양파카의 공간을 눌러 탐색해보세요")
    }
    .padding(24)
}
