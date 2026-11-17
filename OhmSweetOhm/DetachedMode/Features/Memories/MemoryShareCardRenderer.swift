import CoreGraphics

/// Fixed artwork coordinates keep the exported card independent of screen size and app variant.
enum MemoryShareCardRenderer {
    nonisolated static let size = CGSize(width: 1608, height: 3496)

    nonisolated static func render(background: CGImage, character: CGImage, glass: CGImage,
                       photo: CGImage?) throws -> CGImage {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw RenderError.failed
        }
        // All layout coordinates below use the supplied 942 × 2048 reference, from the top left.
        func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: x / 942 * size.width, y: (2048 - y - height) / 2048 * size.height,
                   width: width / 942 * size.width, height: height / 2048 * size.height)
        }
        let canvas = CGRect(origin: .zero, size: size)
        context.interpolationQuality = .high
        context.draw(background, in: canvas)

        if let photo {
            let sphere = rect(330, 859, 300, 300)
            context.saveGState()
            context.addEllipse(in: sphere)
            context.clip()
            // Capture already applies MemoryPhotoFisheye (1.15× zoom + lens distortion).
            // Only aspect-fill the glass here; a second filter would magnify it again.
            let scale = max(sphere.width / CGFloat(photo.width), sphere.height / CGFloat(photo.height))
            let photoSize = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
            context.draw(photo, in: CGRect(x: sphere.midX - photoSize.width / 2,
                                           y: sphere.midY - photoSize.height / 2,
                                           width: photoSize.width, height: photoSize.height))
            context.restoreGState()
        }
        // Draw glass even without a photo, then the supplied transparent character in front.
        context.draw(glass, in: rect(326, 855, 308, 308 * 969 / 859))
        context.draw(character, in: rect(282, 646, 400, 400))
        guard let result = context.makeImage() else { throw RenderError.failed }
        return result
    }

    enum RenderError: Error { case failed }
}
