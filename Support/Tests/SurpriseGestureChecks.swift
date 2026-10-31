import Foundation
import CoreGraphics

@main struct SurpriseGestureChecks {
    static let face = CGPoint(x: 0.5, y: 0.65)
    static func hands(y: CGFloat = 0.8, count: Int = 2, fist: Bool = false) -> [HandTrackingTarget.Candidate] {
        [0.2, 0.8].prefix(count).map {
            .init(center: .init(x: $0, y: y), area: 0.04, isFist: fist, isRaisedHand: !fist)
        }
    }
    static func pose(_ rule: inout SurpriseGestureRule, at time: Double) -> Bool {
        _ = rule.receiveHands(hands(), face: face, at: time)
        return rule.receiveHands(hands(), face: face, at: time + 0.14)
    }
    static func main() {
        for text in ["워!", "워어!!", "와!", "어흥", "BOO!"] { precondition(SurpriseGestureRule.isScarePhrase(text)) }
        for text in ["귀여워", "고마워", "무서워", "친구가 워 하고 놀랬어", "와 줘", ""] {
            precondition(!SurpriseGestureRule.isScarePhrase(text))
        }
        var rule = SurpriseGestureRule()
        precondition(!pose(&rule, at: 0))
        precondition(rule.receiveSpeech("워!", id: 1, at: 0.2))
        precondition(!rule.receiveSpeech("워!", id: 1, at: 0.3), "Partial/final must react once")
        precondition(!pose(&rule, at: 4))
        precondition(!rule.receiveSpeech("워!", id: 1, at: 4.2), "Old utterance must not replay after cooldown")
        precondition(rule.receiveSpeech("워!", id: 2, at: 4.3))
        rule = SurpriseGestureRule()
        precondition(!rule.receiveSpeech("워", id: 1, at: 0))
        precondition(pose(&rule, at: 0.2), "Speech may precede hands")
        rule = SurpriseGestureRule()
        _ = pose(&rule, at: 0)
        precondition(!rule.receiveSpeech("워", id: 1, at: 1.5), "Old hands must expire")
        rule = SurpriseGestureRule()
        _ = rule.receiveSpeech("워", id: 1, at: 0)
        precondition(!pose(&rule, at: 1.5), "Old speech must expire")
        for sample in [hands(count: 1), hands(y: 0.3), hands(fist: true), []] {
            rule = SurpriseGestureRule()
            _ = rule.receiveSpeech("워", id: 1, at: 0)
            _ = rule.receiveHands(sample, face: face, at: 0.1)
            precondition(!rule.receiveHands(sample, face: face, at: 0.24))
        }
        rule = SurpriseGestureRule()
        _ = rule.receiveSpeech("워", id: 1, at: 0)
        _ = rule.receiveHands(hands(), face: face, at: 0.1)
        precondition(!rule.receiveHands(hands(), face: face, at: 0.5), "Tracking gaps must break pose confirmation")
        precondition(!rule.receiveHands(hands(), face: nil, at: 0.6), "Missing face must not confirm pose")
        rule.resetHand()
        precondition(!pose(&rule, at: 0.7), "Camera reset must discard pending speech")
        rule = SurpriseGestureRule()
        _ = pose(&rule, at: 0)
        precondition(rule.receiveSpeech("워", id: 1, at: 0.2))
        _ = pose(&rule, at: 1)
        precondition(!rule.receiveSpeech("워", id: 2, at: 1.2), "Cooldown must suppress a new scare")
        rule = SurpriseGestureRule()
        _ = rule.receiveSpeech("워", id: 1, at: 0)
        rule.invalidateSpeech(id: 1)
        precondition(!pose(&rule, at: 0.2), "A corrected transcript must cancel the pending scare")
        print("PASS: paired scare in both orders, pose validation, stale input, deduplication, reset and cooldown")
    }
}
