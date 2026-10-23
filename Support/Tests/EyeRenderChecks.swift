import AppKit
import SwiftUI

@main
struct EyeRenderChecks {
    @MainActor static func main() {
        let closed = render(.idle, blink: 1)
        // Fully closed eyes have only their intentional white line in the
        // middle band. The old repeated sclera mask leaked a circular rim.
        for y in 0 ..< closed.pixelsHigh where y < 130 || y > 280 {
            for x in 0 ..< closed.pixelsWide {
                let color = closed.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                assert(max(color.redComponent, color.greenComponent, color.blueComponent) < 0.015,
                       "A fully closed eye leaked an outer rim")
            }
        }

        let left = render(.greeting, gaze: CGSize(width: -35, height: 0))
        let right = render(.greeting, gaze: CGSize(width: 35, height: 0))
        let expectedMovement = 70 * 874.0 / OSOEyeGeometry.stageSize.width
        for eye in 0 ..< 2 {
            let delta = heartCenter(right, eye: eye) - heartCenter(left, eye: eye)
            assert(abs(delta - expectedMovement) < 2,
                   "Heart highlights must move with the iris rather than remain on the canvas")
        }
        print("PASS: production raster has no full-blink rim, and both heart highlights track iris gaze")
    }

    @MainActor static func render(_ emotion: OSOEmotion, blink: CGFloat = 0, gaze: CGSize = .zero) -> NSBitmapImageRep {
        let content = YangpacaEyesView(emotion: emotion, blinkProgress: blink, gazeOffset: gaze)
            .frame(width: 874, height: 402).background(.black)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let image = renderer.cgImage else { fatalError("Could not render production eyes") }
        return NSBitmapImageRep(cgImage: image)
    }

    static func heartCenter(_ image: NSBitmapImageRep, eye: Int) -> Double {
        var totalX = 0.0
        var count = 0.0
        for y in 0 ..< image.pixelsHigh {
            for x in (eye * 437) ..< ((eye + 1) * 437) {
                let color = image.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                // Select the large warm-white heart, excluding neutral sclera,
                // gray reflections, brown iris and small golden highlights.
                if color.redComponent > 0.97, color.greenComponent > 0.95,
                   color.greenComponent < 0.985, color.blueComponent > 0.90,
                   color.blueComponent < 0.95, color.redComponent - color.greenComponent > 0.02 {
                    totalX += Double(x)
                    count += 1
                }
            }
        }
        assert(count > 100, "Heart highlight missing from rendered eye")
        return totalX / count
    }
}
