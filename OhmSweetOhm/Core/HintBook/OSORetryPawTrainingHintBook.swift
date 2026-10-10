import SwiftUI

struct OSORetryPawTrainingHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "questionmark.circle.fill",
            message: "다시 손을 훈련시켜보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSORetryPawTrainingHintBook()
    }
}
