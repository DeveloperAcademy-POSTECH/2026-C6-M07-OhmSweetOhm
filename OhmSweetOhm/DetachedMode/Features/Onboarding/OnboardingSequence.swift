import Foundation

nonisolated enum OnboardingStage: Int, Comparable {
    case arrival, meeting, approach, naming
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One clock drives the model and the text, including pauses and reduced motion.
nonisolated enum OnboardingSequence {
    static func advancedElapsed(_ elapsed: TimeInterval, by delta: TimeInterval,
                                hasContinued: Bool, reduceMotion: Bool) -> TimeInterval {
        let meeting = reduceMotion ? 0.2 : 1.8
        let approach = reduceMotion ? 1.5 : 4.5
        if !hasContinued { return min(meeting, elapsed + delta) }
        return max(approach, elapsed) + delta
    }

    static func stage(at elapsed: TimeInterval, reduceMotion: Bool) -> OnboardingStage {
        let boundaries: [Double] = reduceMotion ? [0.2, 1.5, 1.7] : [1.8, 4.5, 7.1]
        if elapsed < boundaries[0] { return .arrival }
        if elapsed < boundaries[1] { return .meeting }
        if elapsed < boundaries[2] { return .approach }
        return .naming
    }

    static func approachProgress(at elapsed: TimeInterval, reduceMotion: Bool) -> Float {
        if reduceMotion { return elapsed >= 1.5 ? 1 : 0 }
        let value = Float(min(1, max(0, (elapsed - 4.5) / 2.6)))
        return value * value * (3 - 2 * value)
    }
}
