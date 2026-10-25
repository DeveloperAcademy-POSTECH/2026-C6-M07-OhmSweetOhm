import Foundation

/// Pair independently classified speech and gestures once, in either order.
nonisolated struct OSOEmotionAgreementRule {
    static let pairingInterval: TimeInterval = 4
    private var gesture: (emotion: OSOEmotion, time: TimeInterval)?
    private var speech: (emotion: OSOEmotion, time: TimeInterval)?

    mutating func receiveGesture(_ emotion: OSOEmotion, at time: TimeInterval) -> OSOEmotion? {
        gesture = (emotion, time)
        return consume()
    }

    mutating func receiveSpeech(_ emotion: OSOEmotion, spokenAt time: TimeInterval) -> OSOEmotion? {
        speech = (emotion, time)
        return consume()
    }

    mutating func invalidateSpeech() { speech = nil }
    mutating func reset() { self = Self() }

    private mutating func consume() -> OSOEmotion? {
        guard let gesture, let speech,
              gesture.time.isFinite, speech.time.isFinite,
              abs(gesture.time - speech.time) <= Self.pairingInterval,
              gesture.emotion != .idle, gesture.emotion == speech.emotion else { return nil }
        self.gesture = nil
        self.speech = nil
        return gesture.emotion
    }
}
