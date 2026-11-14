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
                        .font(.jua(size: geo.size.width * 0.045))
                        .foregroundStyle(.white)
                        .padding(.horizontal, geo.size.width * 0.055)
                        .padding(.vertical, geo.size.width * 0.026)
                        .background(Color(red: 1, green: 0.45, blue: 0), in: Capsule())
                        .offset(x: geo.size.width * 0.065, y: -geo.size.width * 0.022)
                    Text(message)
                        .font(.jua(size: geo.size.width * 0.045))
                        .lineLimit(maximumLines)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(geo.size.width * 0.005)
                        .minimumScaleFactor(0.85)
                        .frame(width: geo.size.width * 0.78, height: geo.size.height * 0.40, alignment: .topLeading)
                        .offset(x: geo.size.width * 0.12, y: geo.size.height * 0.24)
                }
                .contentShape(Rectangle())
            }
            .aspectRatio(313.0 / 190, contentMode: .fit)
    }
}
