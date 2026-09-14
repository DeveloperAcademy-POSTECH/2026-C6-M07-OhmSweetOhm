import Combine
import Foundation
import SwiftData

@MainActor
final class IntimacyManager: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private let modelContext: ModelContext
    private let state: PetRelationshipState

    init(modelContext: ModelContext) {
        self.modelContext = modelContext

        let descriptor = FetchDescriptor<PetRelationshipState>()
        if let savedState = try? modelContext.fetch(descriptor).first {
            state = savedState
        } else {
            let newState = PetRelationshipState()
            modelContext.insert(newState)
            state = newState
        }

        migrateLegacyAffinityIfNeeded()
        synchronizeDerivedLevels()
        save()
    }

    var intimacyXP: Int { state.intimacyXP }
    var currentIntimacyLevel: IntimacyLevel {
        IntimacyLevel.level(forXP: intimacyXP)
    }

    var progressToNextLevel: Double {
        let threshold = currentIntimacyLevel.nextThreshold
        guard threshold > 0 else { return 1 }
        return min(1, Double(intimacyXP) / Double(threshold))
    }

    var nextLevelThreshold: Int { currentIntimacyLevel.nextThreshold }
    var buttPatLevel: Int { state.buttPatLevel }
    var cuteTrickLevel: Int { state.cuteTrickLevel }
    var totalWalkCount: Int { state.totalWalkCount }
    var totalWalkDuration: TimeInterval { state.totalWalkDuration }
    var buttPatCount: Int { state.buttPatCount }
    var cuteTrickCount: Int { state.cuteTrickCount }
    var lastTrainingDate: Date? { state.lastTrainingDate }
    var lastButtPatRewardDate: Date? { state.lastButtPatRewardDate }
    var lastCuteTrickRewardDate: Date? { state.lastCuteTrickRewardDate }

    @discardableResult
    func addIntimacy(_ amount: Int) -> Int {
        guard amount != 0 else { return 0 }

        let previousXP = state.intimacyXP
        let nextXP = min(
            IntimacyLevel.maximumXP,
            max(IntimacyLevel.minimumXP, previousXP + amount)
        )
        let awardedXP = nextXP - previousXP
        guard awardedXP != 0 else { return 0 }

        objectWillChange.send()
        state.intimacyXP = nextXP
        synchronizeDerivedLevels()
        save()
        return awardedXP
    }

    func isUnlocked(_ unlock: PetUnlock) -> Bool {
        currentIntimacyLevel.rawValue >= unlock.requiredLevel.rawValue
    }

    func requiredIntimacy(for unlock: PetUnlock) -> Int {
        unlock.requiredIntimacy
    }

    func unlockDescription(for unlock: PetUnlock) -> String {
        unlock.requirementDescription
    }

    func consumePendingUnlockPresentation() -> PetUnlockPresentation? {
        let level = currentIntimacyLevel
        guard level != .level1,
              level.rawValue > state.lastPresentedUnlockLevel else {
            return nil
        }

        objectWillChange.send()
        state.lastPresentedUnlockLevel = level.rawValue
        save()
        return PetUnlockPresentation(level: level)
    }

    func recordWalk(
        duration: TimeInterval,
        intimacyReward: Int,
        at date: Date = .now
    ) {
        objectWillChange.send()
        state.totalWalkCount += 1
        state.totalWalkDuration += max(0, duration)
        state.lastTrainingDate = date
        state.intimacyXP = min(
            IntimacyLevel.maximumXP,
            state.intimacyXP + max(0, intimacyReward)
        )
        synchronizeDerivedLevels()
        save()
    }

    @discardableResult
    func recordButtPat(
        requestedIntimacyReward: Int,
        at date: Date = .now
    ) -> Int {
        objectWillChange.send()
        state.buttPatCount += 1
        state.lastTrainingDate = date

        let previousXP = state.intimacyXP
        let requestedReward = max(0, requestedIntimacyReward)
        state.intimacyXP = min(IntimacyLevel.maximumXP, previousXP + requestedReward)
        if requestedReward > 0 {
            state.lastButtPatRewardDate = date
        }

        synchronizeDerivedLevels()
        save()
        return state.intimacyXP - previousXP
    }

    @discardableResult
    func recordCuteTrick(
        requestedIntimacyReward: Int,
        at date: Date = .now
    ) -> Int {
        objectWillChange.send()
        state.cuteTrickCount += 1
        state.lastTrainingDate = date

        let previousXP = state.intimacyXP
        let requestedReward = max(0, requestedIntimacyReward)
        state.intimacyXP = min(IntimacyLevel.maximumXP, previousXP + requestedReward)
        if requestedReward > 0 {
            state.lastCuteTrickRewardDate = date
        }

        synchronizeDerivedLevels()
        save()
        return state.intimacyXP - previousXP
    }

    private func synchronizeDerivedLevels() {
        let level = IntimacyLevel.level(forXP: state.intimacyXP).rawValue
        state.intimacyLevel = level
        state.buttPatLevel = level
        state.cuteTrickLevel = level
    }

    private func migrateLegacyAffinityIfNeeded() {
        guard state.intimacyXP == 0 else { return }
        let legacyXP = UserDefaults.standard.integer(forKey: "oso.affinityPoints")
        guard legacyXP > 0 else { return }
        state.intimacyXP = min(IntimacyLevel.maximumXP, legacyXP)
    }

    private func save() {
        try? modelContext.save()
    }
}
