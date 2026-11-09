import Foundation

@main
struct MemoryPresentationChecks {
    @MainActor static func main() {
        let name = "yangpaca.presentation-checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let preview = MemoryStore(defaults: defaults)
        precondition(preview.memories.count == 6)
        var older = preview.memories[0]
        older.id = "older"; older.date = Date(timeIntervalSinceReferenceDate: 100); older.addedAt = nil
        var newer = older
        newer.id = "newer"; newer.date = Date(timeIntervalSinceReferenceDate: 200)
        var newlyAdded = older
        newlyAdded.id = "newly-added"; newlyAdded.addedAt = Date(timeIntervalSinceReferenceDate: 300)
        defaults.set(try! JSONEncoder().encode([newer, older, newlyAdded]), forKey: "yangpaca.ia13.memories")
        let store = MemoryStore(defaults: defaults)
        precondition(store.recent?.id == "newly-added", "Latest memory is independent of source order")
        store.memories = [older, newer]
        precondition(store.recent?.id == "newer", "Legacy records fall back to record date")
        precondition(store.setPhoto(filename: "photo.jpg", for: "newer"))
        precondition(!store.setPhoto(filename: "missing.jpg", for: "not-a-record"))
        let restored = MemoryStore(defaults: defaults)
        precondition(restored.memories.count == 2, "Photo choice cannot create a memory")
        precondition(restored.memories.first(where: { $0.id == "newer" })?.photoFilename == "photo.jpg")
        precondition(restored.memories.first(where: { $0.id == "newer" })?.missionPhotoFilename == nil,
                     "Existing records without a mission photo still decode")
        precondition(store.setPhoto(filename: "mission.jpg", for: "newer", mission: true))
        let twoPhotos = MemoryStore(defaults: defaults).memories.first(where: { $0.id == "newer" })!
        precondition(twoPhotos.photoFilename == "photo.jpg" && twoPhotos.missionPhotoFilename == "mission.jpg",
                     "Mission photo persists independently without replacing the orb photograph")
        var detail = twoPhotos
        detail.completedWishTitle = "나란히 산책하기"
        detail.heardPhrases = ["같이 걸어 보자", "안녕!"]
        detail.keywords = ["산책", "함께"]
        let roundTrip = try! JSONDecoder().decode(Memory.self, from: JSONEncoder().encode(detail))
        precondition(roundTrip.heardPhrases == detail.heardPhrases && roundTrip.completedWishTitle == detail.completedWishTitle)
        precondition(roundTrip.keywords == detail.keywords, "Injected journal keywords round trip without generation")
        precondition(WarpWish.all.count == 5 && Set(WarpWish.all.map(\.id)).count == 5)
        let injected = MemoryStore(defaults: defaults, records: [], detachedAt: Date(timeIntervalSinceReferenceDate: 500))
        precondition(injected.memories.isEmpty && injected.recent == nil, "Host snapshot overrides local preview")
        precondition(injected.lastDetachedAt == Date(timeIntervalSinceReferenceDate: 500))
        let original = defaults.data(forKey: "yangpaca.ia13.memories")
        defaults.set(Data("legacy-pending-session".utf8), forKey: "yangpaca.ia13.session")
        _ = MemoryStore(defaults: defaults)
        precondition(defaults.data(forKey: "yangpaca.ia13.memories") == original,
                     "Loading FE data never completes an old Attach session or generates a record")
        var sample = preview.memories[0]
        precondition(sample.bubbleCandidates.first == sample.note && sample.bubbleCandidates.dropFirst().allSatisfy { $0.hasSuffix("다...") },
                     "Bubble summaries cut only after whole '…다' sentences")
        sample.note = "모르겠어. 인간은 뭘 손이라고 하는걸까"
        precondition(sample.bubbleCandidates == [sample.note, "모르겠어..."], "Casual notes fall back to any sentence end")
        let day = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let fresh = MemoryStore(defaults: defaults, records: preview.memories)
        precondition(!fresh.attachedToday(now: day), "Example records alone never count as today's Attach")
        fresh.lastDetachedAt = day.addingTimeInterval(-60)
        precondition(fresh.attachedToday(now: day), "A Detach today switches the bubble to the latest memory")
        fresh.lastDetachedAt = day.addingTimeInterval(-3 * 86_400)
        var real = preview.memories[1]; real.id = "real"; real.isExample = false; real.addedAt = day.addingTimeInterval(-30)
        fresh.memories.append(real)
        precondition(fresh.attachedToday(now: day), "A real memory added today also counts")
        print("PASS: latest record, empty/injected FE state, photo association persistence, no record generation, sentence-based bubble summary, attached-today switch")
    }
}
