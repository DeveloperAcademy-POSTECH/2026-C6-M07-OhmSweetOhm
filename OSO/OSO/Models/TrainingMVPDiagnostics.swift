#if DEBUG
import Foundation

enum TrainingMVPDiagnostics {
    static func validatePureRules() {
        assert(IntimacyLevel.level(forXP: 0) == .level1)
        assert(IntimacyLevel.level(forXP: 29) == .level1)
        assert(IntimacyLevel.level(forXP: 30) == .level2)
        assert(IntimacyLevel.level(forXP: 69) == .level2)
        assert(IntimacyLevel.level(forXP: 70) == .level3)
        assert(IntimacyLevel.level(forXP: 100) == .level3)

        assert(WalkRewardPolicy.intimacyReward(for: 0) == 0)
        assert(WalkRewardPolicy.intimacyReward(for: 29) == 0)
        assert(WalkRewardPolicy.intimacyReward(for: 30) == 1)
        assert(WalkRewardPolicy.intimacyReward(for: 299) == 1)
        assert(WalkRewardPolicy.intimacyReward(for: 300) == 3)
        assert(WalkRewardPolicy.intimacyReward(for: 899) == 3)
        assert(WalkRewardPolicy.intimacyReward(for: 900) == 6)
        assert(WalkRewardPolicy.intimacyReward(for: 1_799) == 6)
        assert(WalkRewardPolicy.intimacyReward(for: 1_800) == 10)

        let now = Date(timeIntervalSince1970: 10_000)
        assert(TrainingRewardPolicy.isRewardAvailable(
            since: nil,
            at: now,
            cooldown: TrainingRewardPolicy.buttPatCooldown
        ))
        assert(!TrainingRewardPolicy.isRewardAvailable(
            since: now.addingTimeInterval(-29),
            at: now,
            cooldown: TrainingRewardPolicy.buttPatCooldown
        ))
        assert(TrainingRewardPolicy.isRewardAvailable(
            since: now.addingTimeInterval(-30),
            at: now,
            cooldown: TrainingRewardPolicy.buttPatCooldown
        ))

        assert(PetUnlock.cuteTrickWave.requiredLevel == .level1)
        assert(PetUnlock.cuteTrickSpin.requiredLevel == .level2)
        assert(PetUnlock.cuteTrickSpecial.requiredLevel == .level3)
    }
}
#endif
