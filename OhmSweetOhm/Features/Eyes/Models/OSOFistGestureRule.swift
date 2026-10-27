import Foundation
import CoreGraphics

/// Closed fingers plus a short, forceful swing or thrust toward the camera.
/// Camera motion estimates intent; it does not measure physical contact.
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
        // Missing observations must not bridge unrelated gestures or a tracking jump.
        guard let hand, hand.isFist,
              time.isFinite, hand.center.x.isFinite, hand.center.y.isFinite,
              hand.palmArea.isFinite, hand.palmArea >= 0 else {
            samples.removeAll()
            return false
        }
        if let last = samples.last, time <= last.time || time - last.time > 0.15 {
            samples.removeAll()
        }
        samples.append(Sample(center: hand.center, area: hand.palmArea, time: time))
        samples.removeAll { time - $0.time > 0.24 }
        guard samples.count >= 3,
              lastTrigger.map({ time - $0 >= 3 }) ?? true else { return false }
        let current = samples[samples.count - 1]
        let detected = samples.dropLast(2).enumerated().contains { index, previous in
            let duration = current.time - previous.time
            guard duration >= 0.08 else { return false }
            let travel = Self.distance(current.center, previous.center)
            // Require meaningful motion on both sides of an intermediate frame.
            // A single jumped landmark must never look like a strike.
            let intermediates = samples[(index + 1)..<(samples.count - 1)]
            let fastSwing = travel >= 0.24 && travel / duration >= 1.6 && intermediates.contains { middle in
                let dx = current.center.x - previous.center.x
                let dy = current.center.y - previous.center.y
                let progress = ((middle.center.x - previous.center.x) * dx
                              + (middle.center.y - previous.center.y) * dy) / (travel * travel)
                let path = Self.distance(previous.center, middle.center) + Self.distance(middle.center, current.center)
                return (0.2...0.8).contains(progress) && path <= travel * 1.15
            }
            let approaching: Bool
            if previous.area >= 0.001, current.area >= 0.004,
               current.area - previous.area >= 0.003 {
                let areaRatio = current.area / previous.area
                approaching = areaRatio >= 2.6 && (sqrt(areaRatio) - 1) / duration >= 3
                    && intermediates.contains { middle in
                        middle.area >= previous.area * 1.2 && current.area >= middle.area * 1.2
                    }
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
