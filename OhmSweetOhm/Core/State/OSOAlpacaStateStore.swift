import Combine
import Foundation

@MainActor
final class OSOAlpacaStateStore: ObservableObject {
    @Published private(set) var state = OSOAlpacaState()
    @Published var errorMessage: String?
    @Published private(set) var careReactionID: UInt64 = 0
    private(set) var careReactionIsHardware = false
    private var repository: (any OSOCarePersisting)?

    init(repository: (any OSOCarePersisting)? = nil) {
        do {
            let storage = try repository ?? OSOCareRepository()
            let loaded = try storage.load()
            let initial = loaded ?? OSOAlpacaState()
            try storage.save(initial)
            self.repository = storage
            state = initial
            refresh()
        } catch {
            self.repository = nil
            errorMessage = "생활 기록을 불러오지 못했어요. 기존 기록 보호를 위해 돌봄 변경을 중단했어요."
        }
    }

    @discardableResult
    func send(_ command: OSOCareCommand, id: UUID = UUID(), at now: Date = .now) -> Bool {
        do {
            guard let repository else { throw OSOCareError.unavailableStorage }
            var candidate = state
            guard try candidate.apply(command, id: id, at: now) else { return true }
            try repository.save(candidate)
            state = candidate
            switch command {
            case .feedHayRequested:
                careReactionIsHardware = false
                careReactionID &+= 1
            case .carrotProvided:
                careReactionIsHardware = true
                careReactionID &+= 1
            default: break
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    #if DEBUG
    enum FarmDebugAction { case collectSeed, advance }

    /// Test controls use the same candidate/save/publish transaction as normal care.
    @discardableResult
    func debugFarm(_ action: FarmDebugAction, at now: Date = .now) -> Bool {
        do {
            guard let repository else { throw OSOCareError.unavailableStorage }
            var candidate = state
            candidate.refresh(at: now)
            switch action {
            case .collectSeed:
                let duration = OSOCareRules.interactionPerGrass
                let event = OSOInteractionEvent(id: UUID(), startedAt: now.addingTimeInterval(-duration),
                    endedAt: now, data: .init(pettingDuration: duration))
                _ = try candidate.apply(.interactionRecorded(event), id: event.id, at: now)
            case .advance:
                switch candidate.farm.phase {
                case .empty: _ = try candidate.apply(.plantRequested, id: UUID(), at: now)
                case .growing:
                    if candidate.farm.progress(at: now) < 0.5 {
                        candidate.farm.startedAt = now.addingTimeInterval(-OSOCareRules.growthDuration * 0.6)
                        candidate.farm.finishesAt = now.addingTimeInterval(OSOCareRules.growthDuration * 0.4)
                    } else {
                        candidate.farm.finishesAt = now
                        candidate.refresh(at: now)
                    }
                case .readyToHarvest: _ = try candidate.apply(.harvestRequested, id: UUID(), at: now)
                case .drying:
                    candidate.farm.finishesAt = now
                    candidate.refresh(at: now)
                case .readyToStore:
                    _ = try candidate.apply(candidate.farm.hayIsSpoiled(at: now) ? .discardSpoiledHayRequested : .storeHayRequested, id: UUID(), at: now)
                }
            }
            try repository.save(candidate)
            state = candidate
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
    #endif

    func refresh(at now: Date = .now) {
        guard let repository else { return }
        var candidate = state
        candidate.refresh(at: now)
        guard candidate != state else { return }
        do {
            try repository.save(candidate)
            state = candidate
        } catch { errorMessage = "생활 상태를 저장하지 못했어요. 다시 시도해 주세요." }
    }
}
