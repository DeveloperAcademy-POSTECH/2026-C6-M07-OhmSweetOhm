import SwiftUI

/// The photograph stays dynamic behind a shared, softly animated glass sprite.
struct MainMemoryOrbView: View {
    let photo: UIImage?
    let showsPhoto: Bool
    let isPlaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            // Fit the entire 859 × 969 artwork first; its circular glass is
            // centered at (429.5, 429.5), above the separate pedestal.
            let artworkSize = CGSize(width: 859, height: 969)
            let fit = min(geo.size.width / artworkSize.width, geo.size.height / artworkSize.height)
            let width = artworkSize.width * fit
            let height = artworkSize.height * fit
            let photoDiameter = width * 0.96
            ZStack(alignment: .topLeading) {
                if showsPhoto, let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: photoDiameter, height: photoDiameter)
                        .clipShape(Circle())
                        .position(x: width / 2, y: width / 2)
                        .transition(.opacity)
                }
                Image("MainOrbCalmStill").resizable().scaledToFit()
                    .frame(width: width, height: height)
                if !reduceMotion {
                    // GIF has binary alpha. Keep the soft PNG glass underneath and
                    // use the GIF only as a faint moving highlight to avoid jagged glass.
                    CharacterGIFView(reduceMotion: false, isPlaying: isPlaying,
                                     resourceOverride: "MainOrbCalm")
                        .frame(width: width, height: height)
                        .blendMode(.screen).opacity(0.06)
                }
            }
            .frame(width: width, height: height)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: showsPhoto)
        }
        .accessibilityHidden(true)
    }
}
