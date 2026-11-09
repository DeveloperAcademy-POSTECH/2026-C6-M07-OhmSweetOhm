import SwiftUI
import ImageIO

struct LaunchView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var finished = ProcessInfo.processInfo.arguments.contains("--skip-splash")
    var body: some View {
        ZStack {
            if finished { HomeView() }
            else {
                SplashPlayer(reduceMotion: reduceMotion) {
                    withAnimation(.easeOut(duration: 0.45)) { finished = true }
                }
                .ignoresSafeArea().transition(.opacity)
            }
        }.statusBarHidden(!finished)
    }
}

private struct SplashPlayer: UIViewRepresentable {
    let reduceMotion: Bool
    let completion: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = UIColor(red: 1, green: 0.49, blue: 0.09, alpha: 1)
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: container.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        var frames: [UIImage] = []
        var duration = 0.0
        if let url = Bundle.main.url(forResource: "LaunchSplash", withExtension: "gif"),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            for i in 0..<CGImageSourceGetCount(source) {
                guard let cg = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
                // Decode at display resolution to bound the GIF's memory footprint.
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                               kCGImageSourceThumbnailMaxPixelSize: 1200]
                let thumb = CGImageSourceCreateThumbnailAtIndex(source, i, options as CFDictionary) ?? cg
                let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
                let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.07
                let count = max(1, Int((max(0.02, delay) / 0.01).rounded()))
                let frame = UIImage(cgImage: thumb)
                frames.append(contentsOf: Array(repeating: frame, count: count))
                duration += Double(count) * 0.01
            }
        }
        imageView.image = frames.last
        if !reduceMotion {
            imageView.animationImages = frames
            imageView.animationDuration = duration
            imageView.animationRepeatCount = 1
            imageView.startAnimating()
        }
        context.coordinator.image = imageView
        context.coordinator.task = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(reduceMotion ? 0.35 : max(duration, 0.35))) }
            catch { return }
            completion()
        }
        return container
    }
    func updateUIView(_ view: UIView, context: Context) {}
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.task?.cancel()
        coordinator.image?.stopAnimating()
        coordinator.image?.animationImages = nil
    }
    final class Coordinator {
        var task: Task<Void, Never>?
        weak var image: UIImageView?
    }
}
