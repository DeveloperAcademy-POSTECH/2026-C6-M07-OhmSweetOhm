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

/// Home wishes and saved memories share the artwork's actual aspect ratio
/// and the same text area above its tail.
struct HomeSpeechBubbleLayout: View {
    let title: String
    let message: String
    var maximumLines = 3

    var body: some View {
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Image("HomeSpeechBubble").resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                    Text(title)
                        .font(.system(size: geo.size.width * 0.045, weight: .bold, design: .default))
                        .foregroundStyle(.white)
                        .frame(width: geo.size.width * 127 / 313,
                               height: geo.size.width * 34 / 313)
                        .background(Color(red: 1, green: 0.45, blue: 0), in: Capsule())
                        .offset(x: geo.size.width * 0.065, y: -geo.size.width * 0.022)
                    Text(message)
                        .font(.system(size: geo.size.width * 0.045, weight: .bold, design: .default))
                        .lineLimit(maximumLines)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(geo.size.width * 0.015)
                        .minimumScaleFactor(0.85)
                        .frame(width: geo.size.width * 0.76, height: geo.size.height * 0.40, alignment: .topLeading)
                        .offset(x: geo.size.width * 0.12, y: geo.size.height * 0.22)
                }
                .contentShape(Rectangle())
            }
            .aspectRatio(313.0 / 190, contentMode: .fit)
    }
}
