import SwiftUI

/// Independent layers: circle-cropped photograph first, supplied glass PNG on top.
struct OrbView: View {
    let memory: Memory
    var isFavorite = false
    var body: some View {
        GeometryReader { geometry in
            let diameter = min(geometry.size.width, geometry.size.height)
            ZStack {
                Group {
                    if let photo = MemoryPhotoStorage.image(for: memory) {
                        Image(uiImage: photo).resizable().scaledToFill()
                    } else {
                        Circle().fill(Palette.cream)
                            .overlay(Image(systemName: "photo").foregroundStyle(Palette.ink.opacity(0.35)))
                    }
                }
                .frame(width: diameter * 0.92, height: diameter * 0.92)
                .clipShape(Circle())

                Image("MemoryOrbGlass")
                    .resizable().scaledToFit()
                    .frame(width: diameter, height: diameter)
                    .allowsHitTesting(false)
            }
            .frame(width: diameter, height: diameter)
            .overlay(alignment: .bottomTrailing) {
                if isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: diameter * 28 / 220))
                        .foregroundStyle(.white)
                        .frame(width: diameter * 56 / 220, height: diameter * 56 / 220)
                        .background(Palette.orange, in: Circle())
                        .accessibilityHidden(true)
                }
            }
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .shadow(color: .orange.opacity(0.18), radius: 8, y: 3)
        .accessibilityHidden(true)
    }
}
