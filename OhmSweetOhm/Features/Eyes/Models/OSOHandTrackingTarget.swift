import Foundation
import CoreGraphics

/// Coordinates are normalized in the upright, mirrored front-camera image.
nonisolated struct OSOHandTrackingTarget {
    struct Candidate: Sendable {
        let center: CGPoint
        let area: CGFloat
        var wavePoint: CGPoint? = nil
        var isFist = false
        var palmArea: CGFloat = 0
    }

    private(set) var center: CGPoint?
    private var lastSeenTime: TimeInterval = 0

    mutating func selectHand(from hands: [Candidate], at time: TimeInterval) -> CGPoint? {
        let selected: Candidate?
        if let previous = center, time - lastSeenTime < 0.6 {
            // Maintain spatial continuity between hands. A single hand can move
            // across the whole image without the old face-distance gate rejecting it.
            selected = hands.min { distance($0.center, previous) < distance($1.center, previous) }
        } else {
            selected = hands.max { $0.area < $1.area }
        }

        guard let selected else { return nil }
        center = selected.center
        lastSeenTime = time
        return selected.center
    }

    static func gazeOffset(for center: CGPoint, neutralCenter: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CGSize {
        // Soft radial saturation keeps motion continuous near the eye boundary.
        // Unlike clipping X/Y first, it also preserves the target's direction.
        let x = (center.x - neutralCenter.x) * 2.4
        let y = (neutralCenter.y - center.y) * 2.4
        let radius = hypot(x, y)
        let scale = radius > 0 ? tanh(radius) / radius : 1
        return CGSize(width: x * scale * 160, height: y * scale * 100)
    }

    private func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }
}
