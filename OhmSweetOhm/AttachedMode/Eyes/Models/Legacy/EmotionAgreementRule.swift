// EmotionAgreementRule.swift
// 말과 손동작이 같은 감정으로 판정됐는지 짝을 맞추는 이전 방식의 규칙입니다.
// 현재 화면의 말 중심 반응 경로에서는 사용하지 않으며, 기존 동작 회귀 검사를 위해 남겨 둡니다.
// 4초 안의 같은 감정만 한 번 반환하고 소비한 기록은 지웁니다.

import Foundation

/// Pair independently classified speech and gestures once, in either order.
nonisolated struct EmotionAgreementRule {
    static let pairingInterval: TimeInterval = 4
    private var gesture: (emotion: Emotion, time: TimeInterval)?
    private var speech: (emotion: Emotion, time: TimeInterval)?

    mutating func receiveGesture(_ emotion: Emotion, at time: TimeInterval) -> Emotion? {
        gesture = (emotion, time)
        return consume()
    }

    mutating func receiveSpeech(_ emotion: Emotion, spokenAt time: TimeInterval) -> Emotion? {
        speech = (emotion, time)
        return consume()
    }

    mutating func invalidateSpeech() { speech = nil }
    mutating func reset() { self = Self() }

    private mutating func consume() -> Emotion? {
        guard let gesture, let speech,
              gesture.time.isFinite, speech.time.isFinite,
              abs(gesture.time - speech.time) <= Self.pairingInterval,
              gesture.emotion != .idle, gesture.emotion == speech.emotion else { return nil }
        self.gesture = nil
        self.speech = nil
        return gesture.emotion
    }
}
