import Foundation
import CoreGraphics

/// Combine a stable two-hand pose and a short scare utterance in either order.
/// Vision coordinates increase upward; both palms must be near the face or above it.
nonisolated struct SurpriseGestureRule {
    private var raisedSince: TimeInterval?
    private var lastPoseSample: TimeInterval?
    private var lastRaised: TimeInterval?
    private var pendingSpeech: (id: UInt64, time: TimeInterval)?
    private var consumedSpeechID: UInt64?
    private var lastTrigger: TimeInterval?

    static func isScarePhrase(_ text: String) -> Bool {
        let phrase = text.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation }
        return ["워", "워어", "워어어", "와", "와아", "와아아", "어흥", "boo"].contains(phrase)
    }

    mutating func receiveSpeech(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        guard time.isFinite, Self.isScarePhrase(text), consumedSpeechID != id else { return false }
        // Partial/final delivery must not keep an old utterance fresh indefinitely.
        if pendingSpeech?.id != id { pendingSpeech = (id, time) }
        return match(at: time)
    }

    mutating func invalidateSpeech(id: UInt64) {
        if pendingSpeech?.id == id { pendingSpeech = nil }
    }

    mutating func receiveHands(_ hands: [HandTrackingTarget.Candidate], face: CGPoint?, at time: TimeInterval) -> Bool {
        guard time.isFinite else { resetHand(); return false }
        let raised = hands.filter {
            $0.isRaisedHand && !$0.isFist && $0.center.x.isFinite && $0.center.y.isFinite
        }
        let hasPose: Bool
        if let face, face.x.isFinite, face.y.isFinite, raised.count == 2 {
            hasPose = raised.allSatisfy { $0.center.y >= face.y - 0.12 }
                && abs(raised[0].center.x - raised[1].center.x) >= 0.18
                && raised.contains { $0.center.x < face.x }
                && raised.contains { $0.center.x > face.x }
        } else { hasPose = false }
        if let lastPoseSample, time <= lastPoseSample || time - lastPoseSample > 0.25 {
            raisedSince = nil
        }
        lastPoseSample = time
        if hasPose {
            if raisedSince == nil { raisedSince = time }
            if time - (raisedSince ?? time) >= 0.12 { lastRaised = time }
        } else { raisedSince = nil }
        return match(at: time)
    }

    private mutating func match(at time: TimeInterval) -> Bool {
        guard let lastRaised, let speech = pendingSpeech,
              (0...1.2).contains(time - lastRaised), (0...1.2).contains(time - speech.time),
              lastTrigger.map({ time - $0 >= 3 }) ?? true else { return false }
        consumedSpeechID = speech.id
        pendingSpeech = nil
        self.lastRaised = nil
        lastTrigger = time
        return true
    }

    mutating func resetHand() {
        raisedSince = nil
        lastPoseSample = nil
        lastRaised = nil
        pendingSpeech = nil
    }
}
