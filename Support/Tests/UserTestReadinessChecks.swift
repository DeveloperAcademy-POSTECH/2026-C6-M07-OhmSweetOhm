import Foundation

// Stand-in only for OS-owned Live Activity delivery. The real walk view model,
// persistence, inventory transaction and CSV implementation are compiled below.
@MainActor final class OSOWalkLiveActivityManager {
    static let shared = OSOWalkLiveActivityManager()
    func start(startedAt: Date) {}
    func end() {}
    func dismissItemDiscovery() {}
    func replaceItemDiscoveries(with: [OSOWalkMaterial]) {}
    func showItemDiscovery(material: OSOWalkMaterial) {}
}

@main struct UserTestReadinessChecks {
    @MainActor static func main() {
        let suite = "oso-readiness-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let sessions = OSOWalkSessionStore(defaults: defaults)
        let events = OSOTestEventStore(defaults: defaults)
        let inventory = OSOMaterialInventoryStore(userDefaults: defaults)
        let walk = PetCamWalkViewModel(inventoryStore: inventory, sessionStore: sessions, eventStore: events)
        walk.start()
        walk.checkpoint()
        precondition(sessions.load() != nil)
        walk.stop()
        precondition(sessions.load() != nil && !walk.isActive)
        let resumed = PetCamWalkViewModel(inventoryStore: inventory, sessionStore: sessions, eventStore: events)
        precondition(resumed.pendingSession != nil)
        resumed.resumePendingWalk()
        precondition(resumed.isActive && resumed.pendingSession == nil)
        resumed.stop()
        print("PASS: active walk checkpoint survives leaving screen and can resume")

        let snapshot = OSOWalkSessionSnapshot(elapsed: 305, materials: [.sand], nextDiscoveryIndex: 1)
        sessions.save(snapshot)
        let restored = PetCamWalkViewModel(inventoryStore: inventory, sessionStore: sessions, eventStore: events)
        restored.resumePendingWalk()
        restored.handleAppActivation()
        let updated = sessions.load()!
        precondition(updated.nextDiscoveryIndex == 2)
        precondition((1...2).contains(updated.materials.count))
        restored.finish()
        let amount = inventory.totals.values.reduce(0, +)
        precondition(amount == updated.materials.count && sessions.load() == nil)
        precondition(restored.result?.materials.reduce(0, { $0 + $1.amount }) == amount)
        print("PASS: restored discovery thresholds and inventory delivery")

        var finished = updated
        finished.isFinished = true
        sessions.save(finished) // Simulate a crash after inventory delivery, before journal cleanup.
        let retryInventory = OSOMaterialInventoryStore(userDefaults: defaults)
        let retry = PetCamWalkViewModel(inventoryStore: retryInventory, sessionStore: sessions, eventStore: events)
        retry.finishPendingWalk()
        precondition(retryInventory.totals.values.reduce(0, +) == amount)
        precondition(sessions.load() == nil)
        precondition(events.events.filter { $0.name == "walk_finished" }.count == 1)
        print("PASS: interrupted finalization does not deliver materials or log completion twice")

        let before = events.events.count
        let id = UUID()
        events.record("quoted,\"event", outcome: "failed", id: id)
        events.record("duplicate", id: id)
        let reloaded = OSOTestEventStore(defaults: defaults)
        precondition(reloaded.events.count == before + 1)
        precondition(reloaded.participantID == events.participantID)
        precondition(reloaded.csv.contains("\"quoted,\"\"event\""))
        precondition(reloaded.csv.contains("timestamp_utc"))
        print("PASS: event persistence, idempotency, stable installation ID and CSV escaping")

        let legacySuite = "oso-legacy-\(UUID().uuidString)"
        let legacyDefaults = UserDefaults(suiteName: legacySuite)!
        defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
        legacyDefaults.set(try! JSONEncoder().encode([OSOCollectedMaterial(material: .sand, amount: 3)]),
                           forKey: "walk.material-inventory.v1")
        let migrated = OSOMaterialInventoryStore(userDefaults: legacyDefaults)
        migrated.add([OSOCollectedMaterial(material: .sand, amount: 2)], walkID: UUID())
        precondition(OSOMaterialInventoryStore(userDefaults: legacyDefaults).amount(for: .sand) == 5)
        print("PASS: existing material inventory migrates without loss")
    }
}
