import Foundation

/// Local diagnostic metadata only: never records speech, summaries, or photos.
@MainActor
enum DiaryFlowAudit {
    private static var entries: [[String: String]] = {
        guard let data = try? Data(contentsOf: file),
              let saved = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] else { return [] }
        return Array(saved.suffix(500))
    }()
    private static let file = URL.applicationSupportDirectory
        .appending(path: "OhmSweetOhm/diary-flow-audit.json")

    static func record(_ stage: String, session: String? = nil, fields: [String: String] = [:]) {
        var entry = fields
        entry["stage"] = stage
        entry["time"] = ISO8601DateFormatter().string(from: .now)
        entry["session"] = session
        entries.append(entry)
        if entries.count > 500 { entries.removeFirst(entries.count - 500) }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: entries, options: [.sortedKeys]).write(to: file, options: .atomic)
        } catch {
            #if DEBUG
            print("[DiaryAudit] diagnostic_write_failed")
            #endif
        }
        #if DEBUG
        print("[DiaryAudit] \(stage) \(fields)")
        #endif
    }
}
