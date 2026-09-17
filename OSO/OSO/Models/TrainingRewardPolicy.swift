import Foundation

enum WalkRewardPolicy {
    static func intimacyReward(for duration: TimeInterval) -> Int {
        switch max(0, duration) {
        case ..<30:
            0
        case ..<300:
            1
        case ..<900:
            3
        case ..<1_800:
            6
        default:
            10
        }
    }
}

enum TrainingRewardPolicy {
    static let buttPatCooldown: TimeInterval = 30
    static let cuteTrickCooldown: TimeInterval = 60

    static func isRewardAvailable(
        since lastRewardDate: Date?,
        at date: Date,
        cooldown: TimeInterval
    ) -> Bool {
        guard let lastRewardDate else { return true }
        return max(0, date.timeIntervalSince(lastRewardDate)) >= cooldown
    }
}
