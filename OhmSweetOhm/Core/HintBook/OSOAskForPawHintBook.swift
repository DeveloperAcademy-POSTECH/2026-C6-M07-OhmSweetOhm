import SwiftUI

struct OSOAskForPawHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "mic.fill",
            message: "마이크를 누르고 손을 달라고 해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOAskForPawHintBook()
    }
}
