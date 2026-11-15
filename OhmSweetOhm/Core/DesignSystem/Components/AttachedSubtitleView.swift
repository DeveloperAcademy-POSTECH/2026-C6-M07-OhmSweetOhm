import SwiftUI

/// Content-sized subtitle: 12 pt horizontal and 8 pt vertical padding.
struct AttachedSubtitleView: View {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var body: some View {
        Text(message)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(red: 87 / 255.0, green: 87 / 255.0, blue: 87 / 255.0))
            .scaleEffect(1.25)
    }
}

#Preview("자막 여백") {
    VStack(spacing: 16) {
        AttachedSubtitleView("이게 뭐야?")
        AttachedSubtitleView("양파카가 이 순간을 기억하고 싶어해요")
        AttachedSubtitleView("우왓! 위시리스트를 달성했다!")
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
}
