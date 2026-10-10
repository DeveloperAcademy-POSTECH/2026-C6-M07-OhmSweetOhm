import SwiftUI

struct OSORewardSuccessHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "hands.clap.fill",
            message: "성공하면 간식을 줘서 칭찬해보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSORewardSuccessHintBook()
    }
}
