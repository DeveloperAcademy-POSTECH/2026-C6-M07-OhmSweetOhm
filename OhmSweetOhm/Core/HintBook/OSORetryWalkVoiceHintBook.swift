import SwiftUI

struct OSORetryWalkVoiceHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "mic.fill",
            message: "한번 더 '산책 가자'라고 말해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSORetryWalkVoiceHintBook()
    }
}
