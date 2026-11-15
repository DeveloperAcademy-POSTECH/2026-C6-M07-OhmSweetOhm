import SwiftUI

/// Supplied artwork for the carousel and reward card.
struct WishlistGift: View {
    var asset = "WishlistGift"

    var body: some View {
        Image(asset)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
#Preview("선물 이미지") {
    HStack {
        WishlistGift().frame(width: 100, height: 100)
        WishlistGift(asset: "WishlistHeaderGift").frame(width: 140, height: 140)
    }.padding().background(WishlistStyle.peach)
}
