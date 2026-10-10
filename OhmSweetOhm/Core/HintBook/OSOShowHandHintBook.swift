import SwiftUI

struct OSOShowHandHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "hand.raised.fill",
            message: "양파카에게 손을 보여주세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOShowHandHintBook()
    }
}
