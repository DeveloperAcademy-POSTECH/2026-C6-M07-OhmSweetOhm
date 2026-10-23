import Foundation

@main
struct ShakeMotionChecks {
    static let g = OSOPhysicalMotionSample.standardGravity

    static func sample(_ time: Double, _ acceleration: OSOMotionVector = .zero,
                       gravity: OSOMotionVector = .init(x: 0, y: -g, z: 0),
                       rotation: Double = 0) -> OSOPhysicalMotionSample {
        .init(time: time, acceleration: acceleration, gravity: gravity, angularSpeed: rotation)
    }

    /// Three 60-ms pulses separated by low acceleration, as in back/forth shaking.
    static func shake(_ detector: inout OSOShakeDetector, from start: Double,
                      axis: Int = 0, amplitude: Double = 1.8) -> Int {
        var count = 0
        for frame in 0 ..< 24 {
            let phase = frame % 8
            let value = phase < 4 ? amplitude * g * (frame / 8 % 2 == 0 ? 1 : -1) : 0
            let a = OSOMotionVector(x: axis == 0 ? value : 0,
                                    y: axis == 1 ? value : 0,
                                    z: axis == 2 ? value : 0)
            if detector.receive(sample(start + Double(frame) * 0.02, a)) { count += 1 }
        }
        return count
    }

    static func main() {
        for axis in 0 ... 2 {
            var detector = OSOShakeDetector()
            precondition(shake(&detector, from: 1, axis: axis) == 1, "All device axes must trigger once")
            precondition(shake(&detector, from: 1.5, axis: axis) == 0, "Cooldown prevents animation restart")
        }
        var gentle = OSOShakeDetector()
        precondition(shake(&gentle, from: 1, amplitude: 0.6) == 0, "Ordinary motion is not a strong shake")

        var impact = OSOShakeDetector()
        precondition(!impact.receive(sample(1, .init(x: 4 * g, y: 0, z: 0))))
        for frame in 1 ... 100 {
            precondition(!impact.receive(sample(1 + Double(frame) * 0.02)), "One impact cannot qualify")
        }
        var constant = OSOShakeDetector()
        for frame in 0 ... 100 {
            precondition(!constant.receive(sample(Double(frame) * 0.02, .init(x: 2 * g, y: 0, z: 0))),
                         "Sustained acceleration is only one pulse")
        }
        var rotationOnly = OSOShakeDetector()
        for frame in 0 ... 100 {
            let angle = Double(frame) / 20
            let gravity = OSOMotionVector(x: sin(angle) * g, y: cos(angle) * g, z: 0)
            precondition(!rotationOnly.receive(sample(Double(frame) * 0.02, gravity: gravity, rotation: 4)),
                         "Tilting/rotation and gravity cannot qualify without user acceleration")
        }
        let landscape = sample(1, .init(x: 2, y: 3, z: 4), gravity: .init(x: -g, y: 0, z: 0))
        precondition(abs(landscape.verticalAcceleration - 2) < 0.0001)
        precondition(abs(landscape.horizontalAcceleration - 5) < 0.0001)
        let portrait = sample(1, .init(x: 3, y: 2, z: 4))
        precondition(abs(portrait.verticalAcceleration - landscape.verticalAcceleration) < 0.0001)
        precondition(abs(portrait.horizontalAcceleration - landscape.horizontalAcceleration) < 0.0001)

        var continuous = OSOShakeDetector()
        precondition(shake(&continuous, from: 1) == 1)
        for cycle in 1 ... 12 {
            precondition(shake(&continuous, from: 1 + Double(cycle) * 0.48) == 0,
                         "Continuous shaking must settle before rearming, even past cooldown")
        }
        for frame in 0 ... 40 { _ = continuous.receive(sample(7.3 + Double(frame) * 0.02)) }
        precondition(shake(&continuous, from: 8.2) == 1, "Settling rearms the detector")

        var gaps = OSOShakeDetector()
        for start in [1.0, 1.3, 1.6] {
            for frame in 0 ... 3 {
                precondition(!gaps.receive(sample(start + Double(frame) * 0.02, .init(x: 2 * g, y: 0, z: 0))),
                             "Sensor gaps cannot join partial shakes")
            }
        }
        var spikes = OSOShakeDetector()
        for frame in 0 ... 30 {
            let a = frame % 5 == 0 ? OSOMotionVector(x: 3 * g, y: 0, z: 0) : .zero
            precondition(!spikes.receive(sample(Double(frame) * 0.02, a)), "Isolated sensor spikes lack duration")
        }
        precondition(!spikes.receive(sample(.nan)))
        precondition(shake(&spikes, from: 2) == 1, "Invalid samples must not poison future detection")

        var gate = OSOEmotionDecisionGate()
        let stale = gate.begin(at: 0)!
        gate.protect(.dizzy, at: 0.2, duration: OSOShakeDetector.reactionProtection)
        precondition(!gate.isCurrent(stale, at: 0.3))
        precondition(gate.begin(at: 4.4) == nil, "Dizzy holds priority through its return blink")
        precondition(gate.begin(at: 4.6) != nil)
        print("PASS: three-axis strong shake, gravity coordinates, gentle motion, impact/rotation rejection, sustained motion, cooldown, quiet rearm, sample gaps, spikes, invalid samples, and dizzy priority")
    }
}
