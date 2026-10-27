import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Preview the production blink profiles, without crossfading eye geometry.
@main
struct RenderBlinkTransitions {
    @MainActor static func main() throws {
        let path = CommandLine.arguments.dropFirst().first ?? "/tmp/oso-blink-transitions.gif"
        let fps = 24
        let frames = fps * 3
        guard let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                                                 UTType.gif.identifier as CFString, frames, nil) else {
            fatalError("Could not create GIF")
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary:
            [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for frame in 0 ..< frames {
            let time = Double(frame) / Double(fps)
            let content = HStack(spacing: 12) {
                panel(.happy, time: time)
                panel(.surprised, time: time)
                panel(.disappointed, time: time)
            }.padding(14).background(Color(white: 0.20))
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1
            guard let image = renderer.cgImage else { fatalError("Could not render transition") }
            CGImageDestinationAddImage(destination, image, [kCGImagePropertyGIFDictionary:
                [kCGImagePropertyGIFDelayTime: 1.0 / Double(fps)]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { fatalError("Could not finalize GIF") }
        print("Rendered \(path)")
    }

    @MainActor static func panel(_ emotion: OSOEmotion, time: Double) -> some View {
        let state = state(emotion, time: time)
        return VStack(alignment: .leading, spacing: 8) {
            Text(emotion.modelName).font(.system(size: 15)).foregroundStyle(.white)
            YangpacaEyesView(emotion: state.0, blinkProgress: state.1)
                .frame(width: 300, height: 138).background(.black)
        }
    }

    static func state(_ emotion: OSOEmotion, time: Double) -> (OSOEmotion, CGFloat) {
        guard case let .blinkSwap(entry) = OSOEyeMotionSpec.spec(for: emotion).enterTransitionStyle else {
            return (emotion, 0)
        }
        if time < 0.4 { return (.idle, 0) }
        if time < 1.9 { return blink(from: .idle, to: emotion, time: time - 0.4, spec: entry) }
        return blink(from: emotion, to: .idle, time: time - 1.9, spec: .emotionToIdle)
    }

    static func blink(from source: OSOEmotion, to target: OSOEmotion, time: Double,
                      spec: OSOBlinkSwapMotionSpec) -> (OSOEmotion, CGFloat) {
        if time < spec.closeDuration {
            return (source, OSOEyeMotionCurve.easeIn.progress(at: time / spec.closeDuration))
        }
        let swapAt = spec.closeDuration + spec.closedHoldDuration
        if time < swapAt { return (source, 1) }
        let opening = min(max((time - swapAt) / spec.openDuration, 0), 1)
        return (target, 1 - OSOEyeMotionCurve.easeOut.progress(at: opening))
    }
}
