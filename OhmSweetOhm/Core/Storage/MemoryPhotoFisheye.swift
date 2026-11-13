import CoreImage
import CoreImage.CIFilterBuiltins

/// A slight center zoom followed by a gentle fisheye look for memory photos.
nonisolated enum MemoryPhotoFisheye {
    static func apply(to image: CIImage) -> CIImage {
        let bounds = image.extent
        guard !bounds.isEmpty, !bounds.isInfinite else { return image }

        // Bring an arm's-length subject closer before applying lens distortion.
        let zoom: CGFloat = 1.15
        let zoomed = image.transformed(by: CGAffineTransform(
            a: zoom, b: 0, c: 0, d: zoom,
            tx: bounds.midX * (1 - zoom), ty: bounds.midY * (1 - zoom)
        )).cropped(to: bounds)

        let filter = CIFilter.bumpDistortion()
        filter.inputImage = zoomed.clampedToExtent()
        filter.center = CGPoint(x: bounds.midX, y: bounds.midY)
        // Reach the corners without stretching one axis of a landscape photo.
        filter.radius = Float(hypot(bounds.width, bounds.height) * 0.5)
        filter.scale = 0.35
        return filter.outputImage?.cropped(to: bounds) ?? zoomed
    }
}
