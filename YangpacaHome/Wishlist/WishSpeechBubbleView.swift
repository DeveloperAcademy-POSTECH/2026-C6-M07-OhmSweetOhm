import SwiftUI

/// The title badge and navigation triangle are baked into the PNG; only mission copy is overlaid.
/// The entire card (including the triangle) opens the related wishlist, with one accessible tap target.
struct WishSpeechBubbleView: View {
    let wish: WarpWish?
    let onOpen: () -> Void

    private var question: String {
        guard let wish else { return "새로운 즐거움 함께 찾아보기" }
        return wish.question
    }
    private var thought: String {
        wish?.thought ?? "다음에 만나면 꼭 해보고 싶어"
    }

    var body: some View {
        Button(action: onOpen) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height
                ZStack {
                    Image("MissionSpeechLargeType").resizable().scaledToFit()
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(question)
                            .font(.system(size: 15, weight: .regular, design: .rounded))
                            .lineLimit(1).truncationMode(.tail)
                            .foregroundStyle(Palette.ink)
                        Text(thought)
                            .font(.system(size: 15, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.ink.opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.9)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(width: width * 0.72, alignment: .leading)
                    .position(x: width * 0.43, y: height * 0.56)

                }
                .frame(width: width, height: height)
            }
            .aspectRatio(1944.0 / 809, contentMode: .fit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("양파카의 위시리스트, \(question) \(thought)")
        .accessibilityHint("위시리스트를 엽니다")
        .accessibilityIdentifier("homeWishBubble")
    }
}
