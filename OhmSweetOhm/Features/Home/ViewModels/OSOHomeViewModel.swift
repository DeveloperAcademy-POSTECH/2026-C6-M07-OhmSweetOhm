import CoreGraphics
import Combine

@MainActor
final class OSOHomeViewModel: ObservableObject {
    @Published var isARModePresented = false
    @Published var isGalleryPresented = false

    let backgroundImageAspectRatio: CGFloat = 2822.0 / 874.0
    let doorInteractionArea = OSONormalizedRect(
        x: 0.884,
        y: 0.14,
        width: 0.103,
        height: 0.51
    )
    let galleryDoorInteractionArea = OSONormalizedRect(
        x: 0.485,
        y: 0.10,
        width: 0.105,
        height: 0.40
    )
    let sheepArea = OSONormalizedRect(
        x: 0.235,
        y: 0.30,
        width: 0.14,
        height: 0.40
    )

    func homeWorldContentWidth(
        for homeWorldHeight: CGFloat,
        minimumWidth: CGFloat
    ) -> CGFloat {
        max(homeWorldHeight * backgroundImageAspectRatio, minimumWidth)
    }

    func enterARMode() {
        isARModePresented = true
    }

    func enterGallery() {
        isGalleryPresented = true
    }
}
