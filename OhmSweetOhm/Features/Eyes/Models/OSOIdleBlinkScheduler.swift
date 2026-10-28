import Foundation

/// Coordinates spontaneous blinks with gaze without interrupting emotion sequences.
nonisolated struct OSOIdleBlinkScheduler {
    private var nextBlinkTime: TimeInterval?
    private var lastBlinkTime: TimeInterval?
    private var settledBlinkTime: TimeInterval?
    private var isWaitingForFixation = false
    private let minimumBlinkInterval: TimeInterval = 2
    private let maximumMovementDeferral: TimeInterval = 0.45
    private var speechStartedAt: TimeInterval?

    mutating func observeSpeech(_ active: Bool, at time: TimeInterval) {
        speechStartedAt = active ? time : nil
        // A gaze-settling blink should not compete with the listening onset.
        if active { settledBlinkTime = nil }
    }

    mutating func scheduleIfNeeded(at time: TimeInterval, interval: TimeInterval) {
        if nextBlinkTime == nil { nextBlinkTime = time + interval }
    }

    mutating func observe(
        _ phase: OSOGazeMotion.Phase,
        at time: TimeInterval,
        blinkAfterSettling: Bool,
        settlingDelay: TimeInterval
    ) {
        switch phase {
        case .acquiring:
            isWaitingForFixation = true
            settledBlinkTime = nil
        case .fixating:
            if isWaitingForFixation, blinkAfterSettling {
                settledBlinkTime = time + settlingDelay
            }
            isWaitingForFixation = false
        case .pursuing:
            settledBlinkTime = nil
        case .holding, .returning, .searching:
            isWaitingForFixation = false
            settledBlinkTime = nil
        }
    }

    func shouldBlink(at time: TimeInterval, phase: OSOGazeMotion.Phase) -> Bool {
        if let speechStartedAt, time - speechStartedAt < 0.6 { return false }
        guard let nextBlinkTime else { return false }
        var due = min(nextBlinkTime, settledBlinkTime ?? .infinity)
        if let lastBlinkTime { due = max(due, lastBlinkTime + minimumBlinkInterval) }
        guard time >= due else { return false }
        if phase == .acquiring || phase == .pursuing {
            // Continuous hand movement must not suppress blinking indefinitely.
            return time >= due + maximumMovementDeferral
        }
        return true
    }

    mutating func didBlink(at time: TimeInterval, nextInterval: TimeInterval) {
        lastBlinkTime = time
        nextBlinkTime = time + nextInterval
        settledBlinkTime = nil
        isWaitingForFixation = false
    }
}
