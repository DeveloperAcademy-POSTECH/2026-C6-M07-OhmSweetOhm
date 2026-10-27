import CoreGraphics
import Foundation

/// Spatial face continuity only; this does not identify or remember a person.
/// Coordinates come from the upright, mirrored front-camera image.
nonisolated struct OSOPersonTrackingTarget {
    struct Candidate: Sendable {
        let bounds: CGRect
        let confidence: Float
    }

    private(set) var center: CGPoint?
    private var lastSeen: TimeInterval = -.infinity
    private var area: CGFloat = 0

    mutating func selectFace(from faces: [Candidate], at time: TimeInterval) -> CGPoint? {
        guard time.isFinite, time >= lastSeen else { return nil }
        let visible = faces.compactMap { face -> CGRect? in
            let box = face.bounds
            guard face.confidence.isFinite, face.confidence >= 0.5,
                  [box.origin.x, box.origin.y, box.width, box.height].allSatisfy(\.isFinite),
                  box.width > 0, box.height > 0 else { return nil }
            let clipped = box.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !clipped.isNull, clipped.width >= 0.03, clipped.height >= 0.03 else { return nil }
            return clipped
        }
        let selected: CGRect?
        if let center, time - lastSeen <= 0.8 {
            let maximumJump = max(0.16, min(0.4, sqrt(area) * 1.3))
            selected = visible.filter { distance(midpoint($0), center) <= maximumJump }
                .min { distance(midpoint($0), center) < distance(midpoint($1), center) }
        } else {
            selected = visible.max { $0.width * $0.height < $1.width * $1.height }
        }
        guard let selected else { return nil }
        let point = midpoint(selected)
        center = point
        area = selected.width * selected.height
        lastSeen = time
        return point
    }

    static func gazeOffset(for center: CGPoint, neutralCenter: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CGSize {
        let x = (center.x - neutralCenter.x) * 2.4
        let y = (neutralCenter.y - center.y) * 2.4
        let radius = hypot(x, y)
        let scale = radius > 0 ? tanh(radius) / radius : 1
        return CGSize(width: x * scale * 160, height: y * scale * 100)
    }

    private func midpoint(_ box: CGRect) -> CGPoint { CGPoint(x: box.midX, y: box.midY) }
    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
