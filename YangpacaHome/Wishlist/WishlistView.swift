import SwiftUI

/// The supplied 2296×3244 artwork uses a quarter-size 574×811 layout canvas.
/// Text coordinates share its original canvas so every row stays on its printed rule.
private struct WishlistCardLayout {
    static let canvas = CGSize(width: 574, height: 811)
    let scale: CGFloat
    var size: CGSize { CGSize(width: Self.canvas.width * scale, height: Self.canvas.height * scale) }

    init(available: CGSize) {
        scale = min(min(available.width - 16, 440) / Self.canvas.width,
                    (available.height - 40) / Self.canvas.height)
    }
    func rowCenter(_ index: Int) -> CGPoint {
        let rows: [CGFloat] = [358, 421, 484, 550, 615]
        return CGPoint(x: 264 * scale, y: rows[index] * scale)
    }
    var closeInsets: EdgeInsets {
        EdgeInsets(top: size.height * 0.125, leading: 0, bottom: 0, trailing: size.width * 0.14)
    }
}

/// Five fixed rows, without a scroll container. AppOverlay handles backdrop dismissal.
struct WishlistView: View {
    let completedIDs: Set<String>
    var onClose: () -> Void
    var onSelect: (WarpWish) -> Void = { _ in }

    var body: some View {
        GeometryReader { geometry in
            let layout = WishlistCardLayout(available: geometry.size)
            IllustratedCard(size: layout.size, contentInsets: EdgeInsets()) {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(WarpWish.all.enumerated()), id: \.element.id) { index, wish in
                        Button { onSelect(wish) } label: { Text(wish.title)
                            .font(.jua(size: 20 * layout.scale, weight: .regular, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .frame(width: 285 * layout.scale, height: 44 * layout.scale, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .position(layout.rowCenter(index))
                            .accessibilityIdentifier("wishlistRow-" + wish.id)
                            .accessibilityValue(completedIDs.contains(wish.id) ? "완료" : "다음에 함께할 위시")
                    }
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
