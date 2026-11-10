import ImageIO
import SwiftUI

/// Plays the bundled GIF once after the system's static launch screen.
struct SplashView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    @State private var frame: CGImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("SplashBackground")
                if let frame {
                    Image(decorative: frame, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .accessibilityLabel("양파카 시작 화면")
        .task {
            // Prepare the shared character used by the onboarding screens.
            async let playback: Void = playOnce()
            async let preload: Void = characterAssets.preload()
            _ = await (playback, preload)
            guard !Task.isCancelled else { return }
            onFinished()
        }
    }

    @MainActor
    private func playOnce() async {
        guard let url = Bundle.main.url(forResource: "Splash", withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return
        }

        let count = CGImageSourceGetCount(source)
        let clock = ContinuousClock()
        var deadline = clock.now

        // Decode only the current frame instead of retaining the entire GIF in memory.
        for index in 0..<count {
            guard !Task.isCancelled else { return }
            let frameIndex = reduceMotion ? count - 1 : index
            frame = CGImageSourceCreateImageAtIndex(source, frameIndex, nil)
            let properties = CGImageSourceCopyPropertiesAtIndex(source, frameIndex, nil)
                as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
                ?? 0.1
            deadline += .seconds(reduceMotion ? 0.3 : max(delay, 0.02))
            do {
                try await clock.sleep(until: deadline)
            } catch {
                return
            }
            if reduceMotion { break }
        }

        guard !Task.isCancelled else { return }
    }
}
