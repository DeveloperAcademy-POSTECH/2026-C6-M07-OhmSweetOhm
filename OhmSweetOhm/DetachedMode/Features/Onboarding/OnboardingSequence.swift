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

    mutating func next() {
        switch step {
        case .greeting: step = .firstMeeting
        case .firstMeeting: step = .finished
        case .finished: break
        }
    }
}
