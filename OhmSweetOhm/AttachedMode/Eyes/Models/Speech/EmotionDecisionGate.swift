// EmotionDecisionGate.swift
// 받아온 감정 판단을 지금 화면에 적용해도 되는지 확인합니다.
// Ticket은 판단 회차와 만료 시간을 담습니다. 더 최근 입력이 생기면 예전 회차를 적용하지 않습니다.
// 직접 반응 보호 시간과 같은 감정의 반복 간격도 여기서 검사합니다.

import Foundation

/// Only a recent decision for the latest situation may change the expression.
nonisolated struct EmotionDecisionGate {
    struct Ticket: Sendable {
        let revision: UInt64
        let deadline: TimeInterval
    }
    let lifetime: TimeInterval

    init(lifetime: TimeInterval = EmotionTiming.decisionLifetime) {
        self.lifetime = lifetime
    }

    private var revision: UInt64 = 0
    private var protectedUntil: TimeInterval = 0
    private var lastEmotion: Emotion?
    private var lastApplied: TimeInterval = -.infinity

    func canBegin(at time: TimeInterval) -> Bool { time >= protectedUntil }

    mutating func begin(at time: TimeInterval) -> Ticket? {
        guard canBegin(at: time) else { return nil }
        revision &+= 1
        return Ticket(revision: revision, deadline: time + lifetime)
    }

    func isCurrent(_ ticket: Ticket, at time: TimeInterval) -> Bool {
        ticket.revision == revision && time <= ticket.deadline && time >= protectedUntil
    }

    /// Keep a distinct fresh reaction until the minimum animation interval ends.
    /// Repeated emotions remain suppressed rather than replaying later.
    func delayForDistinctReaction(_ emotion: Emotion, ticket: Ticket, at time: TimeInterval) -> TimeInterval? {
        guard isCurrent(ticket, at: time), emotion != .idle, emotion != lastEmotion else { return nil }
        let delay = lastApplied + 1 - time
        if delay > 0 && time + delay <= ticket.deadline {
            return delay
        }
        return nil
    }

    mutating func accept(_ emotion: Emotion, ticket: Ticket, at time: TimeInterval) -> Bool {
        guard isCurrent(ticket, at: time), emotion != .idle else { return false }
        guard time - lastApplied >= 1,
              emotion != lastEmotion || time - lastApplied >= 3 else { return false }
        lastEmotion = emotion
        lastApplied = time
        return true
    }

    mutating func protect(_ emotion: Emotion, at time: TimeInterval, duration: TimeInterval = 2) {
        revision &+= 1
        protectedUntil = time + max(0, duration)
        lastEmotion = emotion
        lastApplied = time
    }

    /// A new utterance can acknowledge an already visible emotion without
    /// replaying its sound, firmware command or full animation.
    mutating func acceptAcknowledgement(_ emotion: Emotion, ticket: Ticket, at time: TimeInterval) -> Bool {
        guard isCurrent(ticket, at: time), emotion != .idle, time - lastApplied >= 1 else { return false }
        lastEmotion = emotion
        lastApplied = time
        return true
    }

    mutating func invalidate() { revision &+= 1 }
}
