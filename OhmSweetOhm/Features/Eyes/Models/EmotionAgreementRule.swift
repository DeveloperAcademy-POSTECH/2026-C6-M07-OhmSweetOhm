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
