import CoreGraphics
import Foundation

@main struct PersonTrackingChecks {
    static func near(_ point: CGPoint?, _ expected: CGPoint) -> Bool {
        guard let point else { return false }
        return hypot(point.x - expected.x, point.y - expected.y) < 0.000001
    }
    static func face(_ x: CGFloat, _ y: CGFloat = 0.5, width: CGFloat = 0.2,
                     height: CGFloat = 0.3, confidence: Float = 1) -> OSOPersonTrackingTarget.Candidate {
        .init(bounds: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height), confidence: confidence)
    }

    static func main() {
        var target = OSOPersonTrackingTarget()
        let a = face(0.25)
        let b = face(0.75, width: 0.1, height: 0.15)
        precondition(near(target.selectFace(from: [b, a], at: 0), CGPoint(x: 0.25, y: 0.5)),
                     "Start with the largest visible face")
        let moved = face(0.28)
        let newcomer = face(0.75, width: 0.35, height: 0.45)
        precondition(near(target.selectFace(from: [newcomer, moved], at: 0.1), CGPoint(x: 0.28, y: 0.5)),
                     "A larger newcomer must not steal the current nearby target")
        precondition(target.selectFace(from: [newcomer], at: 0.2) == nil,
                     "A brief occlusion must not jump to a distant face")
        precondition(target.selectFace(from: [], at: 0.5) == nil)
        precondition(near(target.selectFace(from: [newcomer], at: 1.1), CGPoint(x: 0.75, y: 0.5)),
                     "Reacquire another face after the continuity hold expires")
        let previous = target.center
        precondition(target.selectFace(from: [a], at: 1) == nil && target.center == previous,
                     "Out-of-order frames cannot replace a newer target")
        var invalid = OSOPersonTrackingTarget()
        precondition(invalid.selectFace(from: [face(0.5, confidence: 0.1),
            .init(bounds: .zero, confidence: 1),
            .init(bounds: CGRect(x: CGFloat.nan, y: 0, width: 0.2, height: 0.2), confidence: 1)], at: 0) == nil)
        precondition(invalid.selectFace(from: [face(0.02)], at: 1) != nil,
                     "A partially visible face at the image edge remains usable")
        let left = OSOPersonTrackingTarget.gazeOffset(for: CGPoint(x: 0.2, y: 0.5))
        let right = OSOPersonTrackingTarget.gazeOffset(for: CGPoint(x: 0.8, y: 0.5))
        let up = OSOPersonTrackingTarget.gazeOffset(for: CGPoint(x: 0.5, y: 0.8))
        precondition(left.width < 0 && right.width > 0 && up.height < 0)
        precondition(abs(left.width + right.width) < 0.00001)
        precondition(OSOPersonTrackingTarget.gazeOffset(for: CGPoint(x: 0.3, y: 0.6),
                     neutralCenter: CGPoint(x: 0.3, y: 0.6)) == .zero)
        let attended = OSOListeningGaze.offset(from: right, attention: 0, listening: 1, at: 0, tracksPerson: true)
        precondition(attended == right, "Listening must preserve face tracking instead of forcing center")
        let locked = OSOListeningGaze.offset(from: right, attention: 1, listening: 1, at: 0, tracksPerson: true)
        precondition(locked == .zero, "An explicit expression gaze lock still wins")
        var motion = OSOGazeMotion()
        motion.receive(right, at: 0)
        _ = motion.advance(to: 0.11)
        let held = motion.advance(to: 0.5)
        precondition(held.width > 0, "Brief face loss retains the previous eye position")
        _ = motion.advance(to: 1)
        _ = motion.advance(to: 2)
        precondition(motion.phase == .searching && motion.offset == .zero,
                     "A person leaving the frame eventually releases gaze to neutral")
        print("PASS: face selection, continuity, occlusion, reacquisition, invalid/edge detections, mirrored axes, calibration, listening eye contact and loss-to-neutral")
    }
}
