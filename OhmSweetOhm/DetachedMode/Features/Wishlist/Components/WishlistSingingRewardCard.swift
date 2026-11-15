import SwiftUI

struct WishlistSingingRewardCard: View {
    var unit: CGFloat = 1

    var body: some View {
        HStack(alignment: .top, spacing: 15 * unit) {
            WishlistGift()
                .frame(width: 31 * unit, height: 58 * unit)
                .scaleEffect(1.8)
                .anchorPreference(key: WishlistMilestoneAnchors.self, value: .bounds) { [$0] }
            VStack(alignment: .leading, spacing: 12 * unit) {
                Text("노래 개인기")
                    .font(.system(size: 16 * unit, weight: .bold))
                    .foregroundStyle(WishlistStyle.ink)
                Text("이제 피지컬 디바이스에 부착해\n양파카가 노래하는 특별 공연을 볼 수 있어요")
                    .font(.system(size: 12 * unit, weight: .medium))
                    .foregroundStyle(.gray)
                    .lineSpacing(4 * unit)
                    .fixedSize(horizontal: false, vertical: true)
                TutorialGIFView(resource: "YangpacaSinging")
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12 * unit)
            }
            .padding(24 * unit)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 17 * unit))
            .overlay {
                RoundedRectangle(cornerRadius: 17 * unit)
                    .strokeBorder(Color.gray.opacity(0.12), lineWidth: 1)
            }
        }
        .accessibilityIdentifier("wishlist-singing-reward")
    }
}

#Preview("노래 개인기 잠금 해제") {
    WishlistSingingRewardCard()
        .padding(24)
        .frame(width: 404)
}
