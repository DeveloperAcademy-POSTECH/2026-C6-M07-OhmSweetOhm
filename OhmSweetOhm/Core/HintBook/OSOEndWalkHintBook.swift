import SwiftUI

struct OSOEndWalkHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "xmark",
            message: "상단의 버튼을 눌러 산책을 끝내보세요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOEndWalkHintBook()
    }
}
