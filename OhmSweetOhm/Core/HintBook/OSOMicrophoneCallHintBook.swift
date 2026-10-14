import SwiftUI

struct OSOMicrophoneCallHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "mic.fill",
            message: "마이크를 누르고 양파카를 불러보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOMicrophoneCallHintBook()
    }
}
