import SwiftUI
import ImageIO

/// UIKit owns frame playback; a pause holds the current pose instead of resetting to frame one.
struct CharacterGIFView: UIViewRepresentable {
    var action: CharacterBehavior = .idle
    var reduceMotion: Bool
    var isPlaying: Bool
    var resourceOverride: String? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.isUserInteractionEnabled = false
        let image = UIImageView()
        image.backgroundColor = .clear
        image.contentMode = .scaleAspectFit
        image.isUserInteractionEnabled = false
        image.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(image)
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            image.topAnchor.constraint(equalTo: container.topAnchor),
            image.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        context.coordinator.image = image
        return container
    }
    func updateUIView(_ image: UIView, context: Context) {
        context.coordinator.configure(resource: resourceOverride ?? action.resource, playing: isPlaying && !reduceMotion)
    }
    static func dismantleUIView(_ image: UIView, coordinator: Coordinator) { coordinator.stop() }

    final class Coordinator: NSObject {
        weak var image: UIImageView?
        private var task: Task<Void, Never>?
        private var displayLink: CADisplayLink?
        private var frames: GIFFrames?
        private var resource = ""
        private var playing = false
        private var elapsed: TimeInterval = 0
        private var resumedAt: TimeInterval?
        private var frameIndex = -1

        func configure(resource: String, playing: Bool) {
            if self.resource != resource {
                stop()
                self.resource = resource
                frames = nil
                elapsed = 0
                frameIndex = -1
                image?.image = UIImage(named: resource + "Still") ?? UIImage(named: "BehaviorIdleStill")
            }
            self.playing = playing
            if !playing {
                pause()
                task?.cancel()
                task = nil
            } else if frames != nil {
                resume()
            } else if task == nil {
                load(resource)
            }
        }

        private func load(_ resource: String) {
            task = Task { @MainActor [weak self] in
                let work = Task.detached(priority: .userInitiated) { GIFDecoder.decode(resource: resource) }
                let decoded = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
                guard !Task.isCancelled, let self, self.resource == resource else { return }
                self.task = nil
                self.frames = decoded
                if self.playing { self.resume() }
            }
        }
        private func resume() {
            guard displayLink == nil, frames != nil else { return }
            resumedAt = CACurrentMediaTime()
            let link = CADisplayLink(target: DisplayLinkTarget(self), selector: #selector(DisplayLinkTarget.advance(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        private func pause() {
            if let resumedAt { elapsed += CACurrentMediaTime() - resumedAt }
            resumedAt = nil
            displayLink?.invalidate()
            displayLink = nil
        }
        func stop() {
            pause()
            task?.cancel()
            task = nil
        }
        fileprivate func advance(_ timestamp: TimeInterval) {
            guard let frames, let resumedAt else { return }
            let time = (elapsed + timestamp - resumedAt).truncatingRemainder(dividingBy: frames.duration)
            let index = frames.ends.firstIndex(where: { $0 > time }) ?? 0
            guard index != frameIndex else { return }
            image?.image = frames.images[index]
            frameIndex = index
        }
    }

    private final class DisplayLinkTarget: NSObject {
        weak var coordinator: Coordinator?
        init(_ coordinator: Coordinator) { self.coordinator = coordinator }
        @objc func advance(_ link: CADisplayLink) { coordinator?.advance(link.timestamp) }
    }
}

private struct GIFFrames: @unchecked Sendable {
    nonisolated let images: [UIImage]
    nonisolated let ends: [TimeInterval]
    nonisolated var duration: TimeInterval { ends.last ?? 0.1 }
    nonisolated init(images: [UIImage], ends: [TimeInterval]) { self.images = images; self.ends = ends }
}
private enum GIFDecoder {
    nonisolated static func decode(resource: String) -> GIFFrames? {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        var frames: [UIImage] = []
        var ends: [TimeInterval] = []
        var total = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            if Task.isCancelled { return nil }
            autoreleasepool {
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 640,
                    kCGImageSourceShouldCacheImmediately: true
                ]
                guard let cg = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { return }
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.06
                total += max(0.02, delay)
                frames.append(UIImage(cgImage: cg))
                ends.append(total)
            }
        }
        return frames.isEmpty ? nil : GIFFrames(images: frames, ends: ends)
    }
}
