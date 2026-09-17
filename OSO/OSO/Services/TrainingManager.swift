import Combine
import Foundation

struct WalkCompletionResult: Equatable {
    let duration: TimeInterval
    let intimacyReward: Int
}

@MainActor
final class TrainingManager: ObservableObject {
    private let intimacyManager: IntimacyManager
    private let petActionController: PetActionController

    init(
        intimacyManager: IntimacyManager,
        petActionController: PetActionController
    ) {
        self.intimacyManager = intimacyManager
        self.petActionController = petActionController
    }

    func beginWalk() {
        petActionController.perform(.walkStart)
    }

    func completeWalk(duration: TimeInterval, at date: Date = .now) -> WalkCompletionResult {
        let reward = WalkRewardPolicy.intimacyReward(for: duration)
        intimacyManager.recordWalk(
            duration: duration,
            intimacyReward: reward,
            at: date
        )
        return WalkCompletionResult(duration: duration, intimacyReward: reward)
    }

    func performButtPat(at date: Date = .now) -> ButtPatResult {
        let reaction = Self.buttPatReaction(for: intimacyManager.currentIntimacyLevel)
        petActionController.perform(Self.petAction(for: reaction))

        let elapsed = intimacyManager.lastButtPatRewardDate
            .map { max(0, date.timeIntervalSince($0)) }
        let mayReward = TrainingRewardPolicy.isRewardAvailable(
            since: intimacyManager.lastButtPatRewardDate,
            at: date,
            cooldown: TrainingRewardPolicy.buttPatCooldown
        )
        let awardedXP = intimacyManager.recordButtPat(
            requestedIntimacyReward: mayReward ? 1 : 0,
            at: date
        )
        let cooldownRemaining = mayReward
            ? 0
            : max(0, TrainingRewardPolicy.buttPatCooldown - (elapsed ?? 0))

        return ButtPatResult(
            reaction: reaction,
            intimacyReward: awardedXP,
            rewardCooldownRemaining: cooldownRemaining
        )
    }

    func performCuteTrick(
        _ trick: CuteTrick,
        at date: Date = .now
    ) -> CuteTrickResult? {
        guard intimacyManager.isUnlocked(trick.unlock) else { return nil }

        petActionController.perform(trick.action, duration: trick == .spin ? 1.5 : 1.2)
        let elapsed = intimacyManager.lastCuteTrickRewardDate
            .map { max(0, date.timeIntervalSince($0)) }
        let mayReward = TrainingRewardPolicy.isRewardAvailable(
            since: intimacyManager.lastCuteTrickRewardDate,
            at: date,
            cooldown: TrainingRewardPolicy.cuteTrickCooldown
        )
        let awardedXP = intimacyManager.recordCuteTrick(
            requestedIntimacyReward: mayReward ? 2 : 0,
            at: date
        )
        let cooldownRemaining = mayReward
            ? 0
            : max(0, TrainingRewardPolicy.cuteTrickCooldown - (elapsed ?? 0))

        return CuteTrickResult(
            trick: trick,
            intimacyReward: awardedXP,
            rewardCooldownRemaining: cooldownRemaining
        )
    }

    static func buttPatReaction(for level: IntimacyLevel) -> ButtPatReaction {
        switch level {
        case .level1: .surprised
        case .level2: .happy
        case .level3: .excited
        }
    }

    private static func petAction(for reaction: ButtPatReaction) -> PetAction {
        switch reaction {
        case .surprised: .buttPatSurprised
        case .happy: .buttPatHappy
        case .excited: .buttPatExcited
        }
    }
}
