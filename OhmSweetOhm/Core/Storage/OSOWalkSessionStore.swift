import Foundation

nonisolated struct OSOWalkSessionSnapshot: Codable, Equatable {
    var id = UUID()
    var elapsed: TimeInterval
    var materials: [OSOWalkMaterial]
    var nextDiscoveryIndex: Int
    var isFinished = false
}

@MainActor
final class OSOWalkSessionStore {
    private let defaults: UserDefaults
    private let key = "walk.pending-session.v1"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func load() -> OSOWalkSessionSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(OSOWalkSessionSnapshot.self, from: data)
    }
    func save(_ snapshot: OSOWalkSessionSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }
    func clear() { defaults.removeObject(forKey: key) }
}
