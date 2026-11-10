import SwiftUI

/// The photograph stays dynamic behind a shared, softly animated glass sprite.
struct MainMemoryOrbView: View {
    let photo: UIImage?
    let showsPhoto: Bool
    let isPlaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if showsPhoto, let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: geo.size.width * 0.74, height: geo.size.width * 0.74)
                        .clipShape(Circle())
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.385)
                        .transition(.opacity)
                }
                Image("MainOrbCalmStill").resizable().scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                if !reduceMotion {
                    // GIF has binary alpha. Keep the soft PNG glass underneath and
                    // use the GIF only as a faint moving highlight to avoid jagged glass.
                    CharacterGIFView(reduceMotion: false, isPlaying: isPlaying,
                                     resourceOverride: "MainOrbCalm")
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blendMode(.screen).opacity(0.06)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: showsPhoto)
        }
        .accessibilityHidden(true)
    }
}
