import SwiftUI

/// All four supplied exports are 96×95. Use one shared scale without cropping
/// or resizing their visible artwork independently.
struct StickerIconView: View {
    let asset: String
    let width: CGFloat

    var body: some View {
        Image(asset).resizable().scaledToFit()
            .frame(width: width, height: width * 95 / 96)
            .accessibilityHidden(true)
    }
}
