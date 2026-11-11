import ImageIO
import SwiftUI

/// Decode the displayed frame only, preserving GIF transparency and frame delays.
struct TutorialGIFView: View {
    let resource: String
    var loops = true
    var onFinished: () -> Void = {}
    var onStarted: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame: CGImage?
    @State private var nextFrame = 0
    @State private var hasStarted = false

    var body: some View {
        Group {
            if let frame {
                Image(decorative: frame, scale: 1).resizable()
            } else {
                Color.clear
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            nextFrame = 0
            frame = nil
            hasStarted = false
        }
        .task(id: PlaybackState(resource: resource, active: scenePhase == .active, reduceMotion: reduceMotion)) {
            await play()
        }
    }

    private struct PlaybackState: Equatable {
        let resource: String
        let active: Bool
        let reduceMotion: Bool
    }

    @MainActor
    private func play() async {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary) else { return }
        let count = CGImageSourceGetCount(source)
        guard count > 0, scenePhase == .active else { return }
        if !hasStarted {
            hasStarted = true
            onStarted()
        }
        // Arrival starts and ends on a transparent frame; use its visible middle pose
        // when Reduce Motion is enabled instead of showing an empty first frame.
        if reduceMotion {
            frame = CGImageSourceCreateImageAtIndex(source, count / 2, nil)
            if !loops { onFinished() }
            return
        }
        guard scenePhase == .active else { return }
        let clock = ContinuousClock()
        var deadline = clock.now
        while !Task.isCancelled {
            let index = nextFrame % count
            frame = CGImageSourceCreateImageAtIndex(source, index, nil)
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            deadline += .seconds(max(0.02, delay))
            do { try await clock.sleep(until: deadline) } catch { return }
            if index == count - 1 && !loops {
                onFinished()
                return
            }
            nextFrame = (index + 1) % count
        }
    }
}
