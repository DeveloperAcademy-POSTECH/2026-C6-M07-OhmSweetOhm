import Foundation

nonisolated enum OnboardingStep {
    case greeting, firstMeeting, finished
}

/// The first tap reveals the keepsake; the next tap completes the greeting.
nonisolated struct OnboardingProgress {
    private(set) var step = OnboardingStep.greeting
    private(set) var elapsed: TimeInterval = 0

    mutating func tick(_ delta: TimeInterval) {
        guard delta.isFinite, delta > 0 else { return }
        elapsed += delta
    }

    mutating func previous() {
        switch step {
        case .firstMeeting: step = .greeting
        case .finished: step = .firstMeeting
        case .greeting: break
        }
    }

    mutating func next() {
        switch step {
        case .greeting: step = .firstMeeting
        case .firstMeeting: step = .finished
        case .finished: break
        }
    }
}

/// Wave briefly, then walk right up to the camera before accepting a name.
nonisolated enum OnboardingApproach {
    static let waveDuration: TimeInterval = 1
    static let walkDuration: TimeInterval = 2.6

    static func fraction(at elapsed: TimeInterval, reduceMotion: Bool) -> Double {
        if reduceMotion { return 1 }
        let t = min(1, max(0, (elapsed - waveDuration) / walkDuration))
        return t * t * (3 - 2 * t)
    }

    static func isReady(at elapsed: TimeInterval, reduceMotion: Bool) -> Bool {
        reduceMotion || elapsed >= waveDuration + walkDuration
    }
}
