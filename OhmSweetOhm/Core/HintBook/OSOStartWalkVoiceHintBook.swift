import SwiftUI

struct OSOStartWalkVoiceHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "figure.walk",
            message: "'산책 가자'라고 말해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOStartWalkVoiceHintBook()
    }
}
