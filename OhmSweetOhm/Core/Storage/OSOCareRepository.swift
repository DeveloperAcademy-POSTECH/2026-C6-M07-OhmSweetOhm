import Foundation
import SwiftData

@Model
final class OSOCareSnapshot {
    @Attribute(.unique) var key: String
    var payload: Data
    init(payload: Data) {
        self.key = "alpaca.v1"
        self.payload = payload
    }
}

@MainActor
protocol OSOCarePersisting {
    func load() throws -> OSOAlpacaState?
    func save(_ state: OSOAlpacaState) throws
}

@MainActor
final class OSOCareRepository: OSOCarePersisting {
    private let container: ModelContainer
    private let context: ModelContext

    init(inMemory: Bool = false) throws {
        container = try ModelContainer(
            for: OSOCareSnapshot.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory))
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    func load() throws -> OSOAlpacaState? {
        guard let snapshot = try context.fetch(FetchDescriptor<OSOCareSnapshot>()).first else { return nil }
        var state = try JSONDecoder().decode(OSOAlpacaState.self, from: snapshot.payload)
        guard state.schemaVersion == 1 || state.schemaVersion == 2 else { throw OSOCareError.unavailableStorage }
        if state.schemaVersion == 1 {
            if let start = state.farm.startedAt {
                if state.farm.phase == .growing { state.farm.finishesAt = start.addingTimeInterval(OSOCareRules.growthDuration) }
                if state.farm.phase == .drying { state.farm.finishesAt = start.addingTimeInterval(OSOCareRules.dryingDuration) }
            }
            state.schemaVersion = 2
        }
        return state
    }

    func save(_ state: OSOAlpacaState) throws {
        let data = try JSONEncoder().encode(state)
        do {
            if let snapshot = try context.fetch(FetchDescriptor<OSOCareSnapshot>()).first {
                snapshot.payload = data
            } else {
                context.insert(OSOCareSnapshot(payload: data))
            }
            // State and processed IDs are in one payload and one transaction.
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
