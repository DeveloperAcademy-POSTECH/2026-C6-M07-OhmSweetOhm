import Foundation

@main
struct AffinityTests {
    @MainActor
    static func main() throws {
        let engine = AffinityEngine()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var archive = AffinityArchive()
        let touch = AffinityEvent(type: .petTouched, timestamp: start)
        engine.record(touch, in: &archive)
        precondition(archive.constellation.stars.isEmpty, "A single touch must not create a star")
        precondition(!engine.record(touch, in: &archive), "Duplicate event delivery must be ignored")
        for offset in 1...10 {
            engine.record(AffinityEvent(type: .petTouched, timestamp: start.addingTimeInterval(Double(offset))), in: &archive)
        }
        precondition(archive.pendingWeight == 1, "Repeated taps must be rate limited")
        for offset in 1...4 {
            engine.record(AffinityEvent(type: .petTouched, timestamp: start.addingTimeInterval(Double(offset * 30))), in: &archive)
        }
        precondition(archive.constellation.stars.count == 1)
        precondition(archive.constellation.stars[0].sourceEventIDs.count == 5)
        var mixed = AffinityArchive()
        engine.record(AffinityEvent(type: .conversationCompleted, timestamp: start), in: &mixed)
        engine.record(AffinityEvent(type: .petCalled, timestamp: start), in: &mixed)
        precondition(mixed.constellation.stars.isEmpty)
        engine.record(AffinityEvent(type: .userRespondedToPet, timestamp: start), in: &mixed)
        precondition(mixed.constellation.stars.count == 1)
        var special = AffinityArchive()
        engine.record(AffinityEvent(type: .specialInteraction, timestamp: start), in: &special)
        precondition(special.constellation.stars[0].importance == 1)

        for count in [1, 5, 10, 30, 101] {
            var sky = AffinityArchive()
            for index in 0..<count {
                engine.record(AffinityEvent(type: .specialInteraction,
                    timestamp: start.addingTimeInterval(Double(index * 30))), in: &sky)
            }
            precondition(sky.constellation.stars.count == count)
            precondition(sky.constellation.connections.count == count - 1)
            let ids = Set(sky.constellation.stars.map(\.id))
            precondition(sky.constellation.connections.allSatisfy { ids.contains($0.from) && ids.contains($0.to) })
            for (index, star) in sky.constellation.stars.enumerated() {
                precondition((0.1...0.9).contains(star.starPosition.x) && (0.1...0.9).contains(star.starPosition.y))
                for other in sky.constellation.stars.dropFirst(index + 1) where other.starPosition.page == star.starPosition.page {
                    let dx = (star.starPosition.x - other.starPosition.x) * 320
                    let dy = (star.starPosition.y - other.starPosition.y) * 480
                    precondition(hypot(dx, dy) >= 44, "Tap targets must not overlap")
                }
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("test.json")
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            let persistence = AffinityPersistence(url: url)
            try persistence.save(sky)
            let restored = try persistence.load()
            precondition(restored == sky, "Positions, memories, connections and events must survive relaunch")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = AffinityPersistence(url: directory.appendingPathComponent("test.json"))
        try persistence.save(archive)
        var restored = try persistence.load()
        engine.record(AffinityEvent(type: .focusSessionCompleted, timestamp: start.addingTimeInterval(200)), in: &restored)
        try persistence.save(restored)
        precondition(tryLoad(persistence).pendingWeight == 3, "Partial progress must persist")
        try Data("broken".utf8).write(to: persistence.url)
        let store = AffinityStore(persistence: persistence)
        precondition(store.errorMessage != nil)
        store.record(.specialInteraction)
        let preserved = try Data(contentsOf: persistence.url)
        precondition(preserved == Data("broken".utf8), "Do not overwrite corrupt data")
        #if DEBUG
        store.reset()
        precondition(store.errorMessage == nil)
        store.generateStars(30)
        precondition(store.constellation.stars.count == 30)
        let reopened = AffinityStore(persistence: persistence)
        precondition(reopened.constellation == store.constellation)
        reopened.reset()
        precondition(tryLoad(persistence).events.isEmpty)
        #endif
        print("PASS: accumulation, cooldown, duplicate delivery, mixed/special events, 1/5/10/30/101 stars, spacing, connections, persistence, corrupt-file protection, reset")
    }

    static func tryLoad(_ persistence: AffinityPersistence) -> AffinityArchive {
        try! persistence.load()
    }
}
