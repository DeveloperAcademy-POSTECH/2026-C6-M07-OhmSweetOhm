import SwiftUI

struct WishlistGiftCarousel: View {
    @Binding var selectedGiftID: Int?
    let completedIDs: Set<String>
    var unit: CGFloat = 1
    private var selectedIndex: Int { selectedGiftID ?? 0 }

    var body: some View {
        GeometryReader { carousel in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 47 * unit) {
                    ForEach(Array(WarpWish.all.enumerated()), id: \.element.id) { index, item in
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                selectedGiftID = index
                            }
                        } label: {
                            VStack(spacing: 32 * unit) {
                                WishlistGift(asset: "WishlistHeaderGift").frame(width: 92 * unit, height: 96 * unit)
                                    .scaleEffect(index == selectedIndex ? 1.65 : 0.9625)
                                Text(completedIDs.contains(item.id) ? "✓" : "\(index + 1)")
                                    .font(.system(size: 14 * unit, weight: .bold)).foregroundStyle(.white)
                                    .frame(width: 26 * unit, height: 26 * unit)
                                    .background(WishlistStyle.orange, in: Circle())
                                    .anchorPreference(key: WishlistNumberAnchors.self, value: .bounds) { [$0] }
                            }
                            .opacity(index == selectedIndex ? 1 : 0.35)
                        }
                        .buttonStyle(.plain).id(index)
                        .accessibilityLabel("\(index + 1)번째 위시리스트, \(item.title)")
                        .accessibilityAddTraits(index == selectedIndex ? .isSelected : [])
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 14 * unit)
                .backgroundPreferenceValue(WishlistNumberAnchors.self) { anchors in
                    GeometryReader { geometry in
                        let centers = anchors.map { geometry[$0] }.map { CGPoint(x: $0.midX, y: $0.midY) }
                            .sorted { $0.x < $1.x }
                        Path { path in
                            if let first = centers.first, let last = centers.last {
                                path.move(to: first)
                                path.addLine(to: last)
                            }
                        }
                        .stroke(WishlistStyle.orange.opacity(0.5), lineWidth: 2 * unit)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .contentMargins(.horizontal, max(0, (carousel.size.width - 86 * unit) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $selectedGiftID, anchor: .center)
            .accessibilityIdentifier("wishlistGiftCarousel")
        }
        .frame(height: 190 * unit)
    }
}
private struct WishlistNumberAnchors: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] = []

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}
#Preview("선물 스크롤") {
    WishlistGiftCarouselPreview()
}

private struct WishlistGiftCarouselPreview: View {
    @State private var selection: Int? = 0
    var body: some View {
        WishlistGiftCarousel(selectedGiftID: $selection, completedIDs: [])
            .background(WishlistStyle.peach)
    }
}
