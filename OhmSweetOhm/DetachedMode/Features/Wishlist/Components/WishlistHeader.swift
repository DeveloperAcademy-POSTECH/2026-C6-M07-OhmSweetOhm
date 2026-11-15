import SwiftUI

struct WishlistHeader: View {
    @Binding var selectedGiftID: Int?
    let completedIDs: Set<String>
    let unit: CGFloat
    let topInset: CGFloat
    let onClose: () -> Void
    let onHelp: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                WishlistHeaderButton(
                    symbol: "chevron.left", label: "홈으로 돌아가기", id: "closeWishlist", unit: unit, action: onClose)
                Spacer(minLength: 0)
                Text("양파카 위시리스트").font(.jua(size: 20 * unit)).foregroundStyle(.white)
                Spacer(minLength: 0)
                WishlistHeaderButton(symbol: "questionmark", label: "위시리스트 도움말", id: "wishlistHelp", unit: unit) {
                    onHelp()
                }
            }
            .padding(.horizontal, 16).padding(.top, topInset + 4 * unit)
            Spacer(minLength: 12)
            WishlistGiftCarousel(selectedGiftID: $selectedGiftID, completedIDs: completedIDs, unit: unit)
            Spacer(minLength: 20 * unit)
        }
    }
}
#Preview("헤더") {
    WishlistHeader(selectedGiftID: .constant(0), completedIDs: [], unit: 1, topInset: 58, onClose: {}, onHelp: {})
        .frame(height: 386).background(WishlistStyle.peach)
}
