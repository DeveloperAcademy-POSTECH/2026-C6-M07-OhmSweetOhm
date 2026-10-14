import SwiftUI

struct OSORetryCallHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "questionmark.circle.fill",
            message: "다시 불러보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSORetryCallHintBook()
    }
}
