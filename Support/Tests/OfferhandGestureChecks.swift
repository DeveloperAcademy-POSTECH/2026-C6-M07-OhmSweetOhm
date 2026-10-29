import Foundation
import CoreGraphics

@main struct OfferhandGestureChecks {
    static func main() {
        let wrist = CGPoint(x: 0.5, y: 0.8)
        let fingers: [FistGestureRule.Finger] = [0.42, 0.48, 0.54, 0.60].map { x in
            .init(base: CGPoint(x: x, y: 0.65), middle: CGPoint(x: x, y: 0.55), tip: CGPoint(x: x, y: 0.45))
        }
        precondition(OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: fingers))
        let inverted = fingers.map { FistGestureRule.Finger(base: .init(x: $0.base.x, y: 1 - $0.base.y), middle: .init(x: $0.middle.x, y: 1 - $0.middle.y), tip: .init(x: $0.tip.x, y: 1 - $0.tip.y)) }
        precondition(!OfferhandGestureRule.isDownwardOpenHand(wrist: .init(x: 0.5, y: 0.2), fingers: inverted))
        precondition(OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: Array(fingers.prefix(3))), "One occluded finger is allowed")
        precondition(!OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: Array(fingers.prefix(2))))
        let folded = fingers.map { FistGestureRule.Finger(base: $0.base, middle: $0.middle, tip: .init(x: $0.base.x, y: 0.7)) }
        precondition(!OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: folded))
        func rotated(_ degrees: Double) -> [FistGestureRule.Finger] {
            let angle = degrees * .pi / 180
            func point(_ p: CGPoint) -> CGPoint {
                let x = p.x - wrist.x, y = p.y - wrist.y
                return .init(x: wrist.x + x * cos(angle) - y * sin(angle),
                             y: wrist.y + x * sin(angle) + y * cos(angle))
            }
            return fingers.map { .init(base: point($0.base), middle: point($0.middle), tip: point($0.tip)) }
        }
        for angle in [-40.0, 40.0] {
            precondition(OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: rotated(angle)), "Tilted downward palms should work")
        }
        precondition(!OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: rotated(90)))
        var naturallyCurved = fingers
        naturallyCurved[3] = .init(base: fingers[3].base, middle: fingers[3].middle, tip: .init(x: 0.65, y: 0.51))
        precondition(OfferhandGestureRule.isDownwardOpenHand(wrist: wrist, fingers: naturallyCurved))
        let handSample = HandTrackingTarget.Candidate(center: .zero, area: 0.05, isOfferhand: true)
        var jitter = OfferhandGestureRule()
        precondition(!jitter.receive(handSample, at: 0))
        precondition(!jitter.receive(handSample, at: 0.1))
        precondition(!jitter.receive(nil, at: 0.2))
        precondition(!jitter.receive(handSample, at: 0.3))
        precondition(!jitter.receive(handSample, at: 0.4))
        precondition(jitter.receive(handSample, at: 0.51), "Brief dropout should preserve confirmed hold time")
        var noise = OfferhandGestureRule()
        for frame in 0...20 {
            precondition(!noise.receive(frame % 2 == 0 ? handSample : nil, at: Double(frame) / 10), "Isolated positive frames must not accumulate a hold")
        }
        for fps in [10, 15, 30] {
            var rule = OfferhandGestureRule()
            let hand = HandTrackingTarget.Candidate(center: .init(x: 0.5, y: 0.6), area: 0.05, isOfferhand: true)
            var triggers = 0
            for frame in 0...(fps * 5) {
                if rule.receive(hand, at: Double(frame) / Double(fps)) { triggers += 1 }
            }
            precondition(triggers == 2, "Holding a hand must repeat after the three-second cooldown")
            _ = rule.receive(nil, at: 5.1)
            for frame in 0...fps {
                if rule.receive(hand, at: 5.2 + Double(frame) / Double(fps)) { triggers += 1 }
            }
            precondition(triggers == 2, "Releasing a hand must not bypass the cooldown")
        }
        var rule = OfferhandGestureRule()
        let hand = HandTrackingTarget.Candidate(center: .zero, area: 0.05, isOfferhand: true)
        precondition(!rule.receive(hand, at: 0))
        precondition(!rule.receive(hand, at: 0.4), "Tracking gaps must reset the hold")
        precondition(!rule.receive(nil, at: 0.5))
        precondition(!rule.receive(hand, at: 0.6))
        print("PASS: downward open hand, upward/folded/incomplete rejection, stable hold, release, tracking gap")
    }
}
