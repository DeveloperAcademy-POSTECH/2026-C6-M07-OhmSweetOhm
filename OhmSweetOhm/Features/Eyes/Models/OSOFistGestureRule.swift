import Foundation
import CoreGraphics

/// Closed fingers plus a fast swing or rapid apparent approach to the camera.
nonisolated struct OSOFistGestureRule {
    struct Finger {
        let base: CGPoint
        let middle: CGPoint
        let tip: CGPoint
    }
    private struct Sample {
        let center: CGPoint
        let area: CGFloat
        let time: TimeInterval
    }
    private var samples: [Sample] = []
    private var lastTrigger: TimeInterval?

    static func isClosedFist(wrist: CGPoint, fingers: [Finger]) -> Bool {
        guard fingers.count >= 3 else { return false }
        let folded = fingers.filter { finger in
            let tipToWrist = distance(finger.tip, wrist)
            let middleToWrist = distance(finger.middle, wrist)
            let baseVector = CGPoint(x: finger.base.x - finger.middle.x, y: finger.base.y - finger.middle.y)
            let tipVector = CGPoint(x: finger.tip.x - finger.middle.x, y: finger.tip.y - finger.middle.y)
            let length = hypot(baseVector.x, baseVector.y) * hypot(tipVector.x, tipVector.y)
            guard length > 0.00001 else { return false }
            let cosine = (baseVector.x * tipVector.x + baseVector.y * tipVector.y) / length
            return tipToWrist < middleToWrist * 1.12 && cosine > -0.35
        }.count
        return folded >= 3
    }

    mutating func receive(_ hand: OSOHandTrackingTarget.Candidate?, at time: TimeInterval) -> Bool {
        guard let hand, hand.isFist else {
            if let last = samples.last, time - last.time > 0.25 { samples.removeAll() }
            // An observed open hand must not contribute motion to a later fist.
            if hand != nil { samples.removeAll() }
            return false
        }
        if let last = samples.last, time - last.time > 0.25 { samples.removeAll() }
        samples.append(Sample(center: hand.center, area: hand.palmArea, time: time))
        samples.removeAll { time - $0.time > 0.45 }
        guard samples.count >= 3,
              lastTrigger.map({ time - $0 >= 3 }) ?? true else { return false }
        let current = samples[samples.count - 1]
        let detected = samples.dropLast().contains { previous in
            let duration = current.time - previous.time
            guard duration >= 0.08 else { return false }
            let travel = Self.distance(current.center, previous.center)
            let fastSwing = travel >= 0.12 && travel / duration >= 0.75
            let approaching: Bool
            if previous.area > 0.0001, current.area > previous.area {
                let areaRatio = current.area / previous.area
                approaching = areaRatio >= 1.8 && (sqrt(areaRatio) - 1) / duration >= 0.7
            } else {
                approaching = false
            }
            return fastSwing || approaching
        }
        guard detected else { return false }
        lastTrigger = time
        samples.removeAll()
        return true
    }

    mutating func resetHand() { samples.removeAll() }
    mutating func reset() { self = OSOFistGestureRule() }

    private static func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }
}
