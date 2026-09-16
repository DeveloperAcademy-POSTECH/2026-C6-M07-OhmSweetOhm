import Foundation

struct AffinityPersistence {
    let url: URL

    static var local: AffinityPersistence {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return AffinityPersistence(url: directory.appendingPathComponent("Constellation/affinity-v1.json"))
    }

    func load() throws -> AffinityArchive {
        guard FileManager.default.fileExists(atPath: url.path) else { return AffinityArchive() }
        let archive = try JSONDecoder().decode(AffinityArchive.self, from: Data(contentsOf: url))
        guard archive.version == 1 else { throw PersistenceError.unsupportedVersion }
        return archive
    }

    func save(_ archive: AffinityArchive) throws {
        let data = try JSONEncoder().encode(archive)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    enum PersistenceError: Error { case unsupportedVersion }
}
