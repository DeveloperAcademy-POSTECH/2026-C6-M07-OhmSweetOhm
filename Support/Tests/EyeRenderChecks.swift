import AppKit
import SwiftUI

@main
struct EyeRenderChecks {
    @MainActor static func main() {
        let nod = render(.idle, blink: 1, phase: .nod)
        let closedDown = render(.closedDownFast)
        for y in 0 ..< nod.pixelsHigh {
            for x in 0 ..< nod.pixelsWide {
                let actual = nod.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                let expected = closedDown.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                assert(abs(actual.redComponent - expected.redComponent) < 0.03,
                       "Nod's fully closed frame must match Closed Down Fast")
            }
        }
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
        let expectedMovement = 70 * 874.0 / EyeGeometry.stageSize.width
        for eye in 0 ..< 2 {
            let delta = heartCenter(right, eye: eye) - heartCenter(left, eye: eye)
            assert(abs(delta - expectedMovement) < 2,
                   "Heart highlights must move with the iris rather than remain on the canvas")
        }
        let open = render(.idle)
        let wink = render(.idle, wink: 1)
        var light = [Double](repeating: 0, count: 4)
        for y in 0 ..< open.pixelsHigh {
            for x in 0 ..< open.pixelsWide {
                let eye = x < open.pixelsWide / 2 ? 0 : 1
                for (index, image) in [open, wink].enumerated() {
                    let color = image.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                    light[index * 2 + eye] += color.redComponent + color.greenComponent + color.blueComponent
                }
            }
        }
        assert(light[2] < light[0] * 0.3, "A wink must visibly close the first eye")
        assert(abs(light[3] - light[1]) < 1, "A wink must leave the other eye open")
        print("PASS: no full-blink rim, iris-attached highlights, and wink closes exactly one rendered eye")
    }

    @MainActor static func render(_ emotion: Emotion, blink: CGFloat = 0, gaze: CGSize = .zero,
                                  wink: CGFloat = 0, phase: BlinkPresentationPhase = .transition) -> NSBitmapImageRep {
        let content = YangpacaEyesView(emotion: emotion, winkProgress: wink, blinkProgress: blink,
                                      blinkPresentationPhase: phase, gazeOffset: gaze)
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
