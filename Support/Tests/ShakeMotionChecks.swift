import Foundation

@main
struct ShakeMotionChecks {
    static let g = PhysicalMotionSample.standardGravity
    static func sample(_ time: Double, angle: Double = 0, speed: Double = 0,
                       landscape: Bool = false, impact: Double = 0) -> PhysicalMotionSample {
        let radians = angle * .pi / 180
        let gravity = landscape
            ? MotionVector(x: -cos(radians) * g, y: sin(radians) * g, z: 0)
            : MotionVector(x: sin(radians) * g, y: -cos(radians) * g, z: 0)
        return .init(time: time, acceleration: .init(x: impact * g, y: 0, z: 0),
                     gravity: gravity, angularSpeed: speed)
    }
    static func settle(_ detector: inout ShakeDetector, from start: Double, angle: Double = 0,
                       landscape: Bool = false, frames: Int = 40) {
        for frame in 0..<frames {
            precondition(!detector.receive(sample(start + Double(frame) * 0.02,
                angle: angle, landscape: landscape)))
        }
    }
    static func fall(_ detector: inout ShakeDetector, from start: Double, sign: Double = 1,
                     landscape: Bool = false, duration: Double = 0.4) -> Int {
        var count = 0
        let frames = Int((duration + 0.3) / 0.02)
        for frame in 0...frames {
            let elapsed = Double(frame) * 0.02
            let angle = sign * min(elapsed / duration, 1) * 90
            if detector.receive(sample(start + elapsed, angle: angle,
                speed: elapsed < duration ? .pi / 2 / duration : 0, landscape: landscape)) { count += 1 }
        }
        return count
    }
    static func main() {
        for landscape in [true, false] {
            for sign in [-1.0, 1.0] {
                var detector = ShakeDetector()
                settle(&detector, from: 0, landscape: landscape)
                precondition(fall(&detector, from: 1, sign: sign, landscape: landscape) == 1)
                settle(&detector, from: 1.8, angle: sign * 90, landscape: landscape, frames: 300)
                settle(&detector, from: 8, landscape: landscape)
                precondition(fall(&detector, from: 9, sign: sign, landscape: landscape) == 1,
                             "Standing upright rearms the next fall")
            }
        }
        var slow = ShakeDetector()
        settle(&slow, from: 0)
        precondition(fall(&slow, from: 1, duration: 3) == 0, "Slow repositioning must not trigger")
        var shaking = ShakeDetector()
        settle(&shaking, from: 0)
        for frame in 0..<300 {
            precondition(!shaking.receive(sample(1 + Double(frame) * 0.02,
                angle: sin(Double(frame)) * 15, speed: 5, impact: frame % 8 < 4 ? 2 : -2)),
                         "Repeated strong shaking without tipping must not trigger")
        }
        var spikes = ShakeDetector()
        settle(&spikes, from: 0)
        precondition(!spikes.receive(sample(1, angle: 90, speed: 8, impact: 4)))
        settle(&spikes, from: 1.02)
        var gap = ShakeDetector()
        settle(&gap, from: 0)
        for frame in 0..<20 {
            precondition(!gap.receive(sample(2 + Double(frame) * 0.02, angle: 90, speed: 4)),
                         "A sensor gap must not join a partial fall")
        }
        precondition(!gap.receive(sample(.nan)))
        settle(&gap, from: 3)
        precondition(fall(&gap, from: 4) == 1)
        var gate = EmotionDecisionGate()
        let stale = gate.begin(at: 0)!
        gate.protect(.dizzy, at: 0.2, duration: ShakeDetector.reactionProtection)
        precondition(!gate.isCurrent(stale, at: 0.3))
        precondition(gate.begin(at: 4.4) == nil)
        precondition(gate.begin(at: 4.6) != nil)
        print("PASS: left/right falls, portrait/landscape mounting, no shaking/slow tilt/spike triggers, upright rearm, gaps, invalid samples and dizzy priority")
    }
}
