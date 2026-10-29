// PersonTrackingTarget.swift
// 여러 얼굴 중 위치가 이어지는 얼굴을 골라 시선 목표로 만듭니다.
// 사람의 신원을 인식하거나 기억하지 않고, 위치·크기·신뢰도만 사용합니다.
// 급격한 목표 변경을 제한하고 정규화 좌표를 눈동자 이동량으로 변환합니다.

import CoreGraphics
import Foundation

/// Spatial face continuity only; this does not identify or remember a person.
/// Coordinates come from the upright, mirrored front-camera image.
nonisolated struct PersonTrackingTarget {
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
        // 중심에서는 0으로 나누지 않고, 가장자리에서는 이동량을 부드럽게 줄입니다.
        let scale: CGFloat
        if radius > 0 {
            scale = tanh(radius) / radius
        } else {
            scale = 1
        }
        return CGSize(width: x * scale * 160, height: y * scale * 100)
    }

    private func midpoint(_ box: CGRect) -> CGPoint { CGPoint(x: box.midX, y: box.midY) }
    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
