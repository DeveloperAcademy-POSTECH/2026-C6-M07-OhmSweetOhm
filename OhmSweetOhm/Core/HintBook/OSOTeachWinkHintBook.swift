import SwiftUI

struct OSOTeachWinkHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "pawprint.fill",
            message: "양파카에게 윙크를 가르쳐보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOTeachWinkHintBook()
    }
}
