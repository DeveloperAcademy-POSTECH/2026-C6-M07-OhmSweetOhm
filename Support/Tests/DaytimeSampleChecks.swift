import Foundation

@main struct DaytimeSampleChecks {
    @MainActor static func main() throws {
        let suite = "daytime-samples.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        #if DAYTIME
        let expected = ["처음 만난 날", "이상한 소리", "지구인의 비밀"]
        func verify(_ store: MemoryStore) {
            let samples = store.visibleMemories.sorted { $0.date > $1.date }
            precondition(samples.map(\.title) == expected)
            precondition(samples.map(\.artwork) == (1...3).map { "DaytimeDiarySample\($0)" })
            precondition(samples.allSatisfy { $0.isExample && $0.hasSavedDiary && $0.cardDiary == $0.note })
            precondition(store.completedWishIDs.isEmpty)
        }
        verify(store)
        verify(MemoryStore(defaults: defaults))
        let first = store.visibleMemories[0]
        store.toggleFavorite(first)
        precondition(store.deleteMemory(first))
        precondition(store.resetAll())
        verify(store)
        precondition(store.favoriteMemories.isEmpty)
        precondition(store.resetAll())
        verify(MemoryStore(defaults: defaults))
        #else
        precondition(store.memories.isEmpty)
        precondition(store.resetAll())
        precondition(store.memories.isEmpty)
        #endif
        print("PASS: sample scope, photo order, reload, and repeated reset")
    }
}
