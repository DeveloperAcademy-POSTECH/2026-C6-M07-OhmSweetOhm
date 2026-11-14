import SwiftUI

struct WishSpeechBubbleView: View {
    var title = "양파카의 혼잣말"
    var maximumLines = 3
    var actionHint = "오늘의 위시리스트 안내를 엽니다"
    let wish: WarpWish?
    let message: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HomeSpeechBubbleLayout(title: title, message: message, maximumLines: maximumLines)
        }
        .foregroundStyle(Palette.ink).buttonStyle(.plain)
        .accessibilityLabel(title + ", " + (wish?.title ?? ""))
        .accessibilityValue(message)
        .accessibilityHint(actionHint)
        .accessibilityIdentifier("homeWishBubble")
    }
}
