import UIKit

@MainActor
enum MemoryShareCardExporter {
    static func export(photo: UIImage?) async throws -> URL {
        guard let background = UIImage(named: "MemoryShareBackground")?.cgImage,
              let character = UIImage(named: "MemoryShareCharacter")?.cgImage,
              let glass = UIImage(named: "MainOrbCalmStill")?.cgImage else {
            throw MemoryShareCardRenderer.RenderError.failed
        }
        // Normalize camera orientation before the renderer reads the underlying pixels.
        let normalized: CGImage?
        if let photo {
            let longestSide: CGFloat = 1600
            let scale = min(1, longestSide / max(photo.size.width, photo.size.height))
            let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                photo.draw(in: CGRect(origin: .zero, size: size))
            }.cgImage
        } else {
            normalized = nil
        }
        return try await Task.detached(priority: .userInitiated) {
            let image = try MemoryShareCardRenderer.render(background: background, character: character,
                                                          glass: glass, photo: normalized)
            guard let data = UIImage(cgImage: image).pngData() else {
                throw MemoryShareCardRenderer.RenderError.failed
            }
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("MemoryShare-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("양파카-기억카드.png")
            try data.write(to: url, options: .atomic)
            return url
        }.value
    }
}
