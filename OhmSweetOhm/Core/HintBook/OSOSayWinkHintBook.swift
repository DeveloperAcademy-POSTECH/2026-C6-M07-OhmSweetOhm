import SwiftUI

struct OSOSayWinkHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "mic.fill",
            message: "마이크를 누르고 '윙크'라고 말해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOSayWinkHintBook()
    }
}
