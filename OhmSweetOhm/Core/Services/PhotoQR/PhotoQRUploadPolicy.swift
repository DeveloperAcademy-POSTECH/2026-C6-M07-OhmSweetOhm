import Foundation

/// Shared with the site's free-operation cutoff. This is not a provider billing cap.
nonisolated enum PhotoQRUploadPolicy {
    static let origin = URL(string: "https://one-photo-qr-nov17.hhwbgh47kj.chatgpt.site")!
    static let uploadEnds = Date(timeIntervalSince1970: 1_798_502_400) // 2026-12-29 00:00 UTC
    static let maximumBytes = 1_048_576
    static let maximumPending = 20

    static func acceptsUploads(at now: Date = Date()) -> Bool { now < uploadEnds }

    static func operatorCode(from input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // A chat's Copy action may include Markdown or angle brackets around the URL.
        if text.hasPrefix("["), text.hasSuffix(")"), let marker = text.range(of: "](") {
            text = String(text[marker.upperBound..<text.index(before: text.endIndex)])
        } else if text.hasPrefix("<"), text.hasSuffix(">") {
            text = String(text.dropFirst().dropLast())
        }
        let code: String
        if text.contains("://") {
            guard let url = URLComponents(string: text), url.scheme == "https",
                  url.host == origin.host, url.port == nil, url.user == nil, url.password == nil,
                  url.path.isEmpty || url.path == "/",
                  let fragment = url.fragment,
                  let value = URLComponents(string: "https://local/?" + fragment)?.queryItems?
                    .first(where: { $0.name == "admin" })?.value else { return nil }
            code = value
        } else { code = text }
        guard (16...128).contains(code.count),
              code.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_").contains($0) }) else { return nil }
        return code
    }

    static func validatesPhotoURL(_ url: URL, id: String) -> Bool {
        url.scheme == "https" && url.host == origin.host && url.port == nil && url.user == nil
            && url.password == nil && url.query == nil && url.fragment == nil
            && id.count == 32 && id.allSatisfy({ "0123456789abcdef".contains($0) })
            && url.path == "/p/" + id
    }
}
