import ImageIO
import SwiftUI
import UIKit

/// Plays the bundled animation once for each cold launch, then releases its frames.
struct OSOSplashView: View {
    var onFinished: () -> Void
    @State private var animation: SplashAnimation?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("SplashBackground")
                if let animation {
                    SplashImageView(animation: animation)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .clipped()
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .accessibilityLabel("양파카")
        .task {
            guard let loaded = SplashAnimation.load() else {
                onFinished()
                return
            }
            animation = loaded
            do {
                try await Task.sleep(for: .seconds(loaded.duration))
            } catch {
                return
            }
            onFinished()
        }
    }
}

private struct SplashAnimation {
    let frames: [UIImage]
    let duration: TimeInterval

    static func load() -> SplashAnimation? {
        guard let url = Bundle.main.url(forResource: "YangpacaSplash", withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }

        var frames: [UIImage] = []
        var duration: TimeInterval = 0
        // UIImageView assigns equal time to each frame. Repeat frames in 10 ms
        // increments to preserve the GIF's individual frame delays.
        for index in 0..<CGImageSourceGetCount(source) {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil)
            else { return nil }
            // The supplied screen recording includes a baked-in 9:41 status bar.
            // Clip that strip from every frame before fitting the art to the screen.
            let statusBarHeight = 48
            guard let cropped = image.cropping(to: CGRect(
                x: 0, y: statusBarHeight,
                width: image.width, height: image.height - statusBarHeight
            )) else { return nil }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = max(0.02,
                (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                    ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1)
            let ticks = max(1, Int((delay * 100).rounded()))
            frames.append(contentsOf: repeatElement(UIImage(cgImage: cropped), count: ticks))
            duration += Double(ticks) / 100
        }
        guard !frames.isEmpty else { return nil }
        return SplashAnimation(frames: frames, duration: duration)
    }
}

private struct SplashImageView: UIViewRepresentable {
    let animation: SplashAnimation

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.image = animation.frames.last
        view.animationImages = animation.frames
        view.animationDuration = animation.duration
        view.animationRepeatCount = 1
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.startAnimating()
        return view
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {}

    static func dismantleUIView(_ uiView: UIImageView, coordinator: ()) {
        uiView.stopAnimating()
        uiView.animationImages = nil
    }
}
