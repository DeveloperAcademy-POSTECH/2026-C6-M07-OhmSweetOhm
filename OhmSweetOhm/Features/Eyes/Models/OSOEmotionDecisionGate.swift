import Foundation

/// Only a recent decision for the latest situation may change the expression.
nonisolated struct OSOEmotionDecisionGate {
    struct Ticket: Sendable {
        let revision: UInt64
        let deadline: TimeInterval
    }
    private var revision: UInt64 = 0
    private var protectedUntil: TimeInterval = 0
    private var lastEmotion: OSOEmotion?
    private var lastApplied: TimeInterval = -.infinity

    mutating func begin(at time: TimeInterval) -> Ticket? {
        guard time >= protectedUntil else { return nil }
        revision &+= 1
        return Ticket(revision: revision, deadline: time + 3)
    }

    func isCurrent(_ ticket: Ticket, at time: TimeInterval) -> Bool {
        ticket.revision == revision && time <= ticket.deadline && time >= protectedUntil
    }

    /// Keep a distinct fresh reaction until the minimum animation interval ends.
    /// Repeated emotions remain suppressed rather than replaying later.
    func delayForDistinctReaction(_ emotion: OSOEmotion, ticket: Ticket, at time: TimeInterval) -> TimeInterval? {
        guard isCurrent(ticket, at: time), emotion != .idle, emotion != lastEmotion else { return nil }
        let delay = lastApplied + 1 - time
        return delay > 0 && time + delay <= ticket.deadline ? delay : nil
    }

    mutating func accept(_ emotion: OSOEmotion, ticket: Ticket, at time: TimeInterval) -> Bool {
        guard isCurrent(ticket, at: time), emotion != .idle else { return false }
        guard time - lastApplied >= 1,
              emotion != lastEmotion || time - lastApplied >= 3 else { return false }
        lastEmotion = emotion
        lastApplied = time
        return true
    }

    mutating func protect(_ emotion: OSOEmotion, at time: TimeInterval) {
        revision &+= 1
        protectedUntil = time + 2
        lastEmotion = emotion
        lastApplied = time
    }

    mutating func invalidate() { revision &+= 1 }
}
