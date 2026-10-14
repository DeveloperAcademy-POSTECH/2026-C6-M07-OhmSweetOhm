import SwiftUI

struct OSOTrainingUnavailableHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "pawprint.fill",
            message: "이 훈련은 앱에서는 할 수 없어요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOTrainingUnavailableHintBook()
    }
}
