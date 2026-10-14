import SwiftUI

struct OSOUnknownTrainingCommandHintBook: View {
    var body: some View {
        OSOHintBookView(
            systemImage: "questionmark.circle.fill",
            message: "아직 무슨 말인지 모르는 것 같아요"
        )
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.82)
            .ignoresSafeArea()

        OSOUnknownTrainingCommandHintBook()
    }
}
