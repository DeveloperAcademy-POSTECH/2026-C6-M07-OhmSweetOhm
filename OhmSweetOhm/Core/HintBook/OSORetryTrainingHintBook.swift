import SwiftUI

struct OSORetryTrainingHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "questionmark.circle.fill",
            message: "다시 훈련을 시도해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSORetryTrainingHintBook()
    }
}
