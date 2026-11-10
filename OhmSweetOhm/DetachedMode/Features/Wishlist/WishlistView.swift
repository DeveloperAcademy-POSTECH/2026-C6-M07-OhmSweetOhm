import SwiftUI

/// The supplied 2296×3244 artwork uses a quarter-size 574×811 layout canvas.
/// The title artwork is preserved; list rows are drawn together for consistent spacing.
private struct WishlistCardLayout {
    static let canvas = CGSize(width: 574, height: 811)
    let scale: CGFloat
    var size: CGSize { CGSize(width: Self.canvas.width * scale, height: Self.canvas.height * scale) }

    init(available: CGSize) {
        scale = min(min(available.width - 16, 440) / Self.canvas.width,
                    (available.height - 40) / Self.canvas.height)
    }
    var listSize: CGSize { CGSize(width: 360 * scale, height: 330 * scale) }
    var listCenter: CGPoint { CGPoint(x: 286 * scale, y: 498 * scale) }
    var closeInsets: EdgeInsets {
        EdgeInsets(top: size.height * 0.125, leading: 0, bottom: 0, trailing: size.width * 0.14)
    }
}

/// Six equally spaced rows, without a scroll container.
struct WishlistView: View {
    let completedIDs: Set<String>
    var onClose: () -> Void
    var onSelect: (WarpWish) -> Void = { _ in }

    var body: some View {
        GeometryReader { geometry in
            let layout = WishlistCardLayout(available: geometry.size)
            IllustratedCard(size: layout.size, contentInsets: EdgeInsets()) {
                ZStack(alignment: .topLeading) {
                    // Cover the five baked-in rules and draw all six rows natively.
                    Color.white
                        .frame(width: 374 * layout.scale, height: 350 * layout.scale)
                        .position(layout.listCenter)
                        .accessibilityHidden(true)
                    VStack(spacing: 0) {
                        ForEach(WarpWish.all) { wish in
                            Button { onSelect(wish) } label: {
                                VStack(spacing: 0) {
                                    HStack(spacing: 10 * layout.scale) {
                                        Text(wish.title)
                                            .font(.jua(size: 20 * layout.scale))
                                            .lineLimit(1).minimumScaleFactor(0.85)
                                        Spacer(minLength: 0)
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 13 * layout.scale))
                                            .foregroundStyle(Palette.settingsIcon)
                                            .accessibilityHidden(true)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                    Rectangle().fill(Palette.orange.opacity(0.24))
                                        .frame(height: 1.5 * layout.scale)
                                }
                                .frame(height: layout.listSize.height / CGFloat(WarpWish.all.count))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("wishlistRow-" + wish.id)
                            .accessibilityValue(completedIDs.contains(wish.id) ? "완료" : "다음에 함께할 위시")
                        }
                    }
                    .frame(width: layout.listSize.width, height: layout.listSize.height)
                    .position(layout.listCenter)
                }
                .frame(width: layout.size.width, height: layout.size.height)
            }
            .overlay(alignment: .topTrailing) {
                PageIconButton(symbol: "", label: "위시리스트 닫기", identifier: "closeWishlist", action: onClose)
                    .foregroundStyle(Palette.ink.opacity(0.36))
                    .padding(layout.closeInsets)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("양파카 위시리스트. 양파카의 위시리스트를 함께 이뤄볼까요?")
            .accessibilityAction(.escape, onClose)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(Palette.ink)
    }
}
