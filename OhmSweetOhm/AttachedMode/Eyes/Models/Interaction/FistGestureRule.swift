// FistGestureRule.swift
// 손가락 좌표로 주먹 여부를 확인하고 강한 휘두르기·빠른 접근을 판정합니다.
// 한 프레임의 좌표 튐을 오인하지 않도록 짧은 시간의 여러 샘플과 중간 이동 경로를 함께 확인합니다.
// 조금 짧고 느린 주먹 동작도 허용하되, 경로 확인과 3초 재반응 간격은 유지합니다.

import Foundation
import CoreGraphics

/// Closed fingers plus a short, forceful swing or thrust toward the camera.
/// Camera motion estimates intent; it does not measure physical contact.
nonisolated struct FistGestureRule {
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
        var foldedFingerCount = 0
        for finger in fingers {
            let tipToWrist = distance(finger.tip, wrist)
            let middleToWrist = distance(finger.middle, wrist)
            let baseVector = CGPoint(x: finger.base.x - finger.middle.x, y: finger.base.y - finger.middle.y)
            let tipVector = CGPoint(x: finger.tip.x - finger.middle.x, y: finger.tip.y - finger.middle.y)
            let length = hypot(baseVector.x, baseVector.y) * hypot(tipVector.x, tipVector.y)
            guard length > 0.00001 else { continue }
            let cosine = (baseVector.x * tipVector.x + baseVector.y * tipVector.y) / length
            if tipToWrist < middleToWrist * 1.12 && cosine > -0.35 {
                foldedFingerCount += 1
            }
        }
        return foldedFingerCount >= 3
    }

    mutating func receive(_ hand: HandTrackingTarget.Candidate?, at time: TimeInterval) -> Bool {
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
        guard samples.count >= 3 else { return false }
        if let lastTrigger {
            guard time - lastTrigger >= 3 else { return false }
        }
        let current = samples[samples.count - 1]
        var detected = false
        // 마지막 샘플과 비교하되, 그 사이에 적어도 한 프레임이 있어야 합니다.
        for previousIndex in 0..<(samples.count - 2) {
            let previous = samples[previousIndex]
            let duration = current.time - previous.time
            guard duration >= 0.08 else { continue }
            let travel = Self.distance(current.center, previous.center)
            let intermediates = Array(samples[(previousIndex + 1)..<(samples.count - 1)])
            let fastSwing = Self.isFastSwing(from: previous, to: current,
                                            travel: travel, duration: duration,
                                            intermediates: intermediates)
            let approaching = Self.isFastApproach(from: previous, to: current,
                                                  duration: duration, intermediates: intermediates)
            if fastSwing || approaching {
                detected = true
                break
            }
        }
        guard detected else { return false }
        lastTrigger = time
        samples.removeAll()
        return true
    }

    // 중간 프레임도 이동 경로 위에 있어야 한 프레임의 좌표 튐을 주먹 휘두르기로 오인하지 않습니다.
    private static func isFastSwing(from previous: Sample, to current: Sample,
                                    travel: CGFloat, duration: TimeInterval,
                                    intermediates: [Sample]) -> Bool {
        guard travel >= 0.20, travel / duration >= 1.35 else { return false }
        for middle in intermediates {
            let dx = current.center.x - previous.center.x
            let dy = current.center.y - previous.center.y
            let progress = ((middle.center.x - previous.center.x) * dx
                          + (middle.center.y - previous.center.y) * dy) / (travel * travel)
            let path = distance(previous.center, middle.center) + distance(middle.center, current.center)
            if (0.2...0.8).contains(progress) && path <= travel * 1.15 {
                return true
            }
        }
        return false
    }

    private static func isFastApproach(from previous: Sample, to current: Sample,
                                       duration: TimeInterval, intermediates: [Sample]) -> Bool {
        guard previous.area >= 0.001, current.area >= 0.004,
              current.area - previous.area >= 0.003 else { return false }
        let areaRatio = current.area / previous.area
        guard areaRatio >= 2.2, (sqrt(areaRatio) - 1) / duration >= 2.5 else { return false }
        for middle in intermediates {
            if middle.area >= previous.area * 1.2 && current.area >= middle.area * 1.2 {
                return true
            }
        }
        return false
    }

    mutating func resetHand() { samples.removeAll() }
    mutating func reset() { self = FistGestureRule() }

    private static func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }
}
