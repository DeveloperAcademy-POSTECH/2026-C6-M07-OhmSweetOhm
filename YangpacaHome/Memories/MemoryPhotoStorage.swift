import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Imported photos live in Application Support; the glass overlay is never baked in.
@MainActor
enum MemoryPhotoStorage {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()
    private static var directory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("MemoryPhotos", isDirectory: true)
    }
    static func image(for memory: Memory) -> UIImage? {
        if let filename = memory.photoFilename {
            return image(filename: filename)
        }
        return memory.artwork == "SampleMemoryPhoto" ? UIImage(named: "SampleMemoryPhoto") : nil
    }
    static func image(filename: String) -> UIImage? {
        guard filename == URL(fileURLWithPath: filename).lastPathComponent else { return nil }
        if let image = cache.object(forKey: filename as NSString) { return image }
        guard let image = UIImage(contentsOfFile: directory.appendingPathComponent(filename).path) else { return nil }
        cache.setObject(image, forKey: filename as NSString, cost: Int(image.size.width * image.size.height * 4))
        return image
    }
    static func save(_ data: Data) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.9) else {
            throw PhotoError.unreadable
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = UUID().uuidString + ".jpg"
        try jpeg.write(to: directory.appendingPathComponent(filename), options: .atomic)
        return filename
    }
    static func remove(_ filename: String) {
        guard filename == URL(fileURLWithPath: filename).lastPathComponent else { return }
        cache.removeObject(forKey: filename as NSString)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
    }
    enum PhotoError: LocalizedError {
        case unreadable, unavailableMemory
        var errorDescription: String? {
            switch self {
            case .unreadable: "사진을 열지 못했어요. 다른 사진으로 다시 시도해 주세요."
            case .unavailableMemory: "기억에 사진을 연결하지 못했어요. 다시 시도해 주세요."
            }
        }
    }
}
