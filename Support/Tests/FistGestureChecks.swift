import Foundation
import CoreGraphics

@main
struct FistGestureChecks {
    static func hand(_ x: CGFloat = 0.5, _ area: CGFloat = 0.01, fist: Bool = true) -> HandTrackingTarget.Candidate {
        .init(center: CGPoint(x: x, y: 0.5), area: area, isFist: fist, palmArea: area)
    }

    static func replay(_ frames: [(Double, HandTrackingTarget.Candidate?)]) -> Bool {
        var rule = FistGestureRule()
        var triggered = false
        for (time, sample) in frames {
            if rule.receive(sample, at: time) { triggered = true }
        }
        return triggered
    }

    static func main() {
        for fps in [10, 15, 30] {
            let approach = (0...fps).map { frame in
                let t = Double(frame) / Double(fps)
                return (t, Optional(hand(0.5, 0.01 * pow(1 + t, 2))))
            }
            precondition(!replay(approach), "Ordinary approach must remain calm")
            let swing = (0...fps).map { frame in
                let t = Double(frame) / Double(fps)
                return (t, Optional(hand(0.2 + 0.5 * t)))
            }
            precondition(!replay(swing), "Casual lateral movement must remain calm")
            let strikeFrames = Int(ceil(Double(fps) * 0.133))
            let strike = (0...strikeFrames).map { frame in
                let t = Double(frame) / Double(fps)
                return (t, Optional(hand(0.2 + 2.7 * t)))
            }
            precondition(replay(strike), "Forceful swing must trigger at supported tracking rates")
            let thrust = (0...strikeFrames).map { frame in
                let t = Double(frame) / Double(fps)
                return (t, Optional(hand(0.5, 0.01 * pow(1 + 7.5 * t, 2))))
            }
            precondition(replay(thrust), "Forceful thrust must trigger")
            let moderateFrames = Int(ceil(Double(fps) * 0.2))
            let moderateSwing = (0...moderateFrames).map { frame in
                let t = Double(frame) / Double(fps)
                return (t, Optional(hand(0.2 + 1.4 * t)))
            }
            precondition(replay(moderateSwing), "A slightly slower, shorter punch must trigger at supported tracking rates")
        }
        precondition(replay([(0, hand(0.5, 0.01)), (0.075, hand(0.5, 0.015)), (0.15, hand(0.5, 0.023))]),
                     "A less pronounced thrust must trigger with consistent intermediate growth")
        precondition(!replay([(0, hand()), (0.067, hand()), (0.134, hand(0.9, 0.05))]),
                     "One landmark jump must not trigger")
        precondition(!replay([(0, hand(0.5, 0.0001)), (0.067, hand(0.5, 0.0004)), (0.134, hand(0.5, 0.001))]),
                     "Tiny distant scale changes must not trigger")
        precondition(!replay([(0, hand(0.2)), (0.067, nil), (0.134, hand(0.38)), (0.201, hand(0.56))]),
                     "Tracking loss must break the gesture")
        precondition(!replay([(0, hand(0.2)), (0.067, hand(0.38, fist: false)), (0.134, hand(0.56))]),
                     "An open hand must break the gesture")
        precondition(!replay([(0, hand(0.2)), (0.2, hand(0.38)), (0.4, hand(0.56))]),
                     "Stale samples must not combine")
        precondition(!replay([(0, hand(0.2)), (0.067, hand(.nan)), (0.134, hand(0.56))]),
                     "Invalid coordinates must break the gesture")
        var rule = FistGestureRule()
        func strike(at start: Double) -> Bool {
            var fired = false
            for frame in 0...2 {
                if rule.receive(hand(0.2 + CGFloat(frame) * 0.18), at: start + Double(frame) / 15) { fired = true }
            }
            return fired
        }
        precondition(strike(at: 0))
        precondition(!strike(at: 1), "Cooldown must suppress a repeated strike")
        precondition(strike(at: 3.2), "A new strike after cooldown must trigger")
        rule.resetHand()
        precondition(!strike(at: 3.5), "Tracking reset must preserve cooldown")
        rule.reset()
        precondition(strike(at: 4), "Session reset must clear cooldown")
        print("PASS: forceful swings/thrusts, gentle approach/movement rejection, single-frame jitter, distant scale noise, tracking loss, open hand, stale/invalid samples, cooldown and resets")
    }
}
