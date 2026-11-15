import SwiftUI

/// Preserve the supplied artwork's aspect ratio inside a shared square slot.
struct StickerIconView: View {
    let asset: String
    let width: CGFloat

    var body: some View {
        Image(asset).resizable().scaledToFit()
            .frame(width: width, height: width)
            .accessibilityHidden(true)
    }
}
