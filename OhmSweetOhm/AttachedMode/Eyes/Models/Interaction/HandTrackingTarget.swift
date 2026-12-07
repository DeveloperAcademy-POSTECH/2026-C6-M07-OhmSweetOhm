// HandTrackingTarget.swift
// 카메라에서 감지된 여러 손 중 이어서 추적할 손을 고릅니다.
// 직전 손과 가까운 대상을 우선하고, 추적이 끊겼다면 가장 큰 손을 선택합니다.
// 좌표는 방향 보정과 좌우 반전이 적용된 이미지의 0~1 범위이며, gazeOffset은 이를 눈동자 이동량으로 바꿉니다.

import Foundation
import CoreGraphics

/// Coordinates are normalized in the upright, mirrored front-camera image.
nonisolated struct HandTrackingTarget {
    struct Candidate: Sendable {
        let center: CGPoint
        let area: CGFloat
        var wavePoint: CGPoint? = nil
        var isFist = false
        var isOfferhand = false
        var palmArea: CGFloat = 0
        var isRaisedHand = false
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
        // 중심에서는 0으로 나누지 않고, 가장자리에서는 이동량을 부드럽게 줄입니다.
        let scale: CGFloat
        if radius > 0 {
            scale = tanh(radius) / radius
        } else {
            scale = 1
        }
        return CGSize(width: x * scale * 160, height: y * scale * 100)
    }

    private func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }
}
