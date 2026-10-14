import SwiftUI

struct OSOYampacaDidNotUnderstandHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "questionmark.circle.fill",
            message: "양파카가 알아듣지 못한 것 같아요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOYampacaDidNotUnderstandHintBook()
    }
}
