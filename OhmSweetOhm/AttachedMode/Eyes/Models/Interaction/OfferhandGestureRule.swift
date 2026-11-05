// 아래를 향해 펼친 손을 잠시 유지하면 손 내밀기 동작을 요청합니다.
import Foundation
import CoreGraphics

nonisolated struct OfferhandGestureRule {
    private var lastSample: TimeInterval?
    private var lastPositive: TimeInterval?
    private var supportedDuration: TimeInterval = 0
    private var positiveSamples = 0
    private var wasPositive = false
    private var lastTrigger: TimeInterval?

    // Vision coordinates increase upward. Use palm-relative geometry so hand
    // size, natural finger curvature and one occluded finger remain tolerable.
    static func isDownwardOpenHand(wrist: CGPoint, fingers: [FistGestureRule.Finger]) -> Bool {
        guard (3...4).contains(fingers.count), wrist.x.isFinite, wrist.y.isFinite,
              fingers.allSatisfy({ finger in
                  [finger.base, finger.middle, finger.tip].allSatisfy { $0.x.isFinite && $0.y.isFinite }
              }) else { return false }
        let bases = fingers.map(\.base)
        let palmCenter = CGPoint(x: bases.map(\.x).reduce(0, +) / CGFloat(bases.count),
                                 y: bases.map(\.y).reduce(0, +) / CGFloat(bases.count))
        let palmDX = palmCenter.x - wrist.x
        let palmDY = palmCenter.y - wrist.y
        let palmScale = hypot(palmDX, palmDY)
        let palmWidth = bases.flatMap { a in bases.map { b in hypot(a.x - b.x, a.y - b.y) } }.max() ?? 0
        guard palmScale >= 0.02, palmWidth >= palmScale * 0.3,
              -palmDY >= palmScale * 0.45 else { return false }
        let extended = fingers.filter { finger in
            let dx = finger.tip.x - finger.base.x
            let dy = finger.tip.y - finger.base.y
            let length = hypot(dx, dy)
            let first = hypot(finger.middle.x - finger.base.x, finger.middle.y - finger.base.y)
            let second = hypot(finger.tip.x - finger.middle.x, finger.tip.y - finger.middle.y)
            // At least a downward diagonal, mostly extended, continuing away
            // from the wrist. A naturally shorter/curved little finger may fail.
            return length >= palmScale * 0.45 && -dy >= length * 0.55
                && length >= (first + second) * 0.8
                && hypot(finger.tip.x - wrist.x, finger.tip.y - wrist.y) >= palmScale * 1.25
                && (dx * palmDX + dy * palmDY) >= length * palmScale * 0.45
        }.count
        return extended >= 3
    }

    mutating func receive(_ hand: HandTrackingTarget.Candidate?, at time: TimeInterval) -> Bool {
        guard time.isFinite else { resetHand(); return false }
        if let lastSample, time <= lastSample || time - lastSample > 0.25 { resetHand() }
        let previousSample = lastSample
        lastSample = time
        guard let hand, hand.isOfferhand, !hand.isFist else {
            // Brief landmark dropouts do not erase an otherwise stable pose.
            // They never add time toward recognition; a fist cancels immediately.
            if hand?.isFist == true || lastPositive.map({ time - $0 > 0.25 }) ?? true { resetHand() }
            wasPositive = false
            return false
        }
        if let lastPositive, time - lastPositive > 0.25 { resetHand(); lastSample = time }
        if wasPositive, let previousSample { supportedDuration += time - previousSample }
        wasPositive = true
        lastPositive = time
        positiveSamples += 1
        guard supportedDuration >= 0.3, positiveSamples >= 3,
              lastTrigger.map({ time - $0 >= 3 }) ?? true else { return false }
        lastTrigger = time
        return true
    }

    mutating func resetHand() {
        lastSample = nil
        lastPositive = nil
        supportedDuration = 0
        positiveSamples = 0
        wasPositive = false
    }
}
