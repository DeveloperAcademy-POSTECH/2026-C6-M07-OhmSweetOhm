import SwiftUI

struct GalleryWorldView: View {
    var body: some View {
        GeometryReader { geometry in
            let viewportSize = geometry.size
            let worldWidth = max(
                viewportSize.height * GalleryWorldDesignTokens.aspectRatio,
                viewportSize.width
            )

            ScrollView(.horizontal, showsIndicators: false) {
                Image("gallery_background")
                    .resizable()
                    .scaledToFill()
                    .frame(width: worldWidth, height: viewportSize.height)
                    .clipped()
                    .background(HorizontalScrollBounceDisabler())
            }
        }
        .ignoresSafeArea()
    }
}

private enum GalleryWorldDesignTokens {
    static let aspectRatio: CGFloat = 3568.0 / 1748.0
}
