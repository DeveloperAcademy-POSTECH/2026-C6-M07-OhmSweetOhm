import SwiftUI

@MainActor
final class AffinityStore: ObservableObject {
    @Published private(set) var archive = AffinityArchive()
    @Published private(set) var errorMessage: String?
    private let persistence: AffinityPersistence
    private let engine = AffinityEngine()
    private var loadFailed = false

    var constellation: ConstellationState { archive.constellation }

    init(persistence: AffinityPersistence = .local) {
        self.persistence = persistence
        reload()
    }

    func reload() {
        do {
            archive = try persistence.load()
            errorMessage = nil
            loadFailed = false
        } catch {
            loadFailed = true
            errorMessage = "기억을 불러오지 못했어요. 기존 파일을 보존하고 있어요. 다시 시도해 주세요."
        }
    }

    func record(_ type: AffinityEventType, metadata: [String: String] = [:]) {
        guard !loadFailed else { return }
        var next = archive
        engine.record(AffinityEvent(type: type, metadata: metadata), in: &next)
        commit(next)
    }

    private func commit(_ next: AffinityArchive) {
        do {
            try persistence.save(next)
            archive = next
            errorMessage = nil
        } catch {
            errorMessage = "기억을 저장하지 못했어요. 상호작용을 다시 시도해 주세요."
        }
    }

    #if DEBUG
    func generateInteraction(_ type: AffinityEventType) {
        guard !loadFailed else { return }
        var next = archive
        let debugEngine = AffinityEngine(rules: AffinityRules(repetitionCooldown: 0))
        debugEngine.record(AffinityEvent(type: type, metadata: ["source": "debug"]), in: &next)
        commit(next)
    }

    /// Appends through the real engine, without replacing existing memories.
    func generateStars(_ count: Int) {
        guard !loadFailed else { return }
        var next = archive
        let debugEngine = AffinityEngine(rules: AffinityRules(repetitionCooldown: 0))
        for _ in 0..<count {
            debugEngine.record(AffinityEvent(type: .specialInteraction,
                                       metadata: ["source": "debug"]), in: &next)
        }
        commit(next)
    }

    func reset() {
        commit(AffinityArchive())
        if errorMessage == nil { loadFailed = false }
    }
    #endif
}
