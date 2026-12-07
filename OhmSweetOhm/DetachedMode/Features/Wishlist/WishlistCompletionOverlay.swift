import SwiftUI

/// Shown over the detached home after completing a wish and removing the phone.
struct WishlistCompletionOverlay: View {
    let wishID: String
    let onWishlist: () -> Void

    private var ordinal: String {
        guard let index = WarpWish.all.firstIndex(where: { $0.id == wishID }) else { return "" }
        return ["첫번째", "두번째", "세번째", "네번째"][index]
    }

    var body: some View {
        GeometryReader { geometry in
            let unit = min(geometry.size.width / 404, geometry.size.height / 874)
            ZStack {
                Color.black.opacity(0.95)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                Text("양파카가 \(ordinal)\n위시리스트를 달성했어요")
                    .font(.jua(size: 24 * unit))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6 * unit)
                    .fixedSize(horizontal: false, vertical: true)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.245)

                TutorialGIFView(resource: "WishlistAchievement", loops: false)
                    .aspectRatio(920.0 / 872, contentMode: .fit)
                    .frame(width: 400 * unit, height: 400 * unit)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.48)
                    .allowsHitTesting(false)

                Text("이제 언제든 양파카의\n특별 공연을 볼 수 있어요")
                    .font(.system(size: 16 * unit, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4 * unit)
                    .fixedSize(horizontal: false, vertical: true)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.7)

                Button("위시리스트로 가기", action: onWishlist)
                    .font(.system(size: 16 * unit, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 182 * unit, height: 46 * unit)
                    .background(WishlistStyle.orange, in: Capsule())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("achievementOpenWishlist")
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.8)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("wishlist-completion-overlay")
    }
}

#Preview("위시리스트 달성 후 탈착 안내") {
    WishlistCompletionOverlay(wishID: "greeting", onWishlist: {})
        .background {
            Image("WishlistBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
        .preferredColorScheme(.light)
}
