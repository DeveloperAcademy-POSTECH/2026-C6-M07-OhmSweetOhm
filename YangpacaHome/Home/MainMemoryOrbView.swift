import SwiftUI

/// Fixed prop, shared by all actions. Only the optional photograph changes.
struct MainMemoryOrbView: View {
    let photo: UIImage?
    let showsPhoto: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Image("MainOrbFixed").resizable().scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                if showsPhoto {
                    ZStack {
                        Group {
                            if let photo { Image(uiImage: photo).resizable().scaledToFill() }
                            else { Color(red: 1, green: 0.94, blue: 0.85).overlay(Image(systemName: "photo").foregroundStyle(Palette.orange)) }
                        }
                        .frame(width: geo.size.width * 0.70, height: geo.size.width * 0.70)
                        .clipShape(Circle())
                        Image("MemoryOrbGlass").resizable().scaledToFit()
                            .frame(width: geo.size.width * 0.78, height: geo.size.width * 0.78)
                    }
                    .position(x: geo.size.width * 0.5, y: geo.size.height * 0.385)
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: showsPhoto)
        }
        .accessibilityHidden(true)
    }
}
