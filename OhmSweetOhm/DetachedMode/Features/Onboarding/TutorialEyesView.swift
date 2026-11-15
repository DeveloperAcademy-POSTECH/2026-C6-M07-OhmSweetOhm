import SwiftUI

/// Supplied blinking-eye GIF, preserving its proportions and playback timing.
struct TutorialEyesView: View {
    var body: some View {
        TutorialGIFView(resource: "EyesBlinkLook")
            .aspectRatio(550.0 / 230.0, contentMode: .fit)
    }
}
