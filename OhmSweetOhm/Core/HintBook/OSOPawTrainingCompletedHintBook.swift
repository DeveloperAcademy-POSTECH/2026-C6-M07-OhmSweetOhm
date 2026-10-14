import SwiftUI

struct OSOPawTrainingCompletedHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "pawprint.fill",
            message: "양파카가 잘 학습했어요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOPawTrainingCompletedHintBook()
    }
}
