import SwiftUI

/// Shared paper treatment for native popup content without baked-in text.
struct PopupPaper: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 30).fill(Palette.setting)
            .rotationEffect(.degrees(4))
            .overlay(RoundedRectangle(cornerRadius: 30).fill(.white))
            .accessibilityHidden(true)
    }
}
