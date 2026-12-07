// Mounted-device fall detection from gravity and rotation. No repeated-shake trigger.
import Foundation

/// Device axes: +x right, +y toward the top, +z out of the screen.
/// All acceleration values below are m/s², not raw accelerometer g values.
nonisolated struct MotionVector: Sendable {
    var x: Double
    var y: Double
    var z: Double
    static let zero = Self(x: 0, y: 0, z: 0)
    var magnitude: Double { sqrt(x * x + y * y + z * z) }
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    func dot(_ other: Self) -> Double { x * other.x + y * other.y + z * other.z }
}

nonisolated struct PhysicalMotionSample: Sendable {
    static let standardGravity = 9.80665
    let time: TimeInterval
    let acceleration: MotionVector
    let gravity: MotionVector
    /// Gyroscope magnitude in radians/second.
    let angularSpeed: Double

    /// Gravity supplies physical up regardless of portrait/landscape orientation.
    var verticalAcceleration: Double {
        let length = gravity.magnitude
        return length > 0.1 ? -acceleration.dot(gravity) / length : 0
    }
    var horizontalAcceleration: Double {
        sqrt(max(0, pow(acceleration.magnitude, 2) - pow(verticalAcceleration, 2)))
    }
    var isValid: Bool {
        time.isFinite && acceleration.isFinite && gravity.isFinite && angularSpeed.isFinite
    }
}

/// Detects a rapid tip from the mounted resting posture. The legacy type name is
/// retained for existing build/test source lists; repeated shaking is not a trigger.
nonisolated struct ShakeDetector {
    static let reactionProtection: TimeInterval = 4.3
    static let cooldown: TimeInterval = 4.5
    private var baseline: MotionVector?
    private var calibrationSince: TimeInterval?
    private var calibrationGravity: MotionVector?
    private var lastTime: TimeInterval?
    private var lastUprightAt: TimeInterval?
    private var fastRotationAt: TimeInterval?
    private var tippedSince: TimeInterval?
    private var uprightSince: TimeInterval?
    private var cooldownUntil: TimeInterval = -.infinity
    private var isArmed = true

    private func angle(_ a: MotionVector, _ b: MotionVector) -> Double {
        acos(min(1, max(-1, a.dot(b) / (a.magnitude * b.magnitude)))) * 180 / .pi
    }

    mutating func receive(_ sample: PhysicalMotionSample) -> Bool {
        guard sample.isValid, sample.gravity.magnitude > 0.1, sample.angularSpeed >= 0 else {
            clearCandidate()
            lastTime = nil
            calibrationSince = nil
            return false
        }
        if let lastTime, sample.time <= lastTime { return false }
        if let lastTime, sample.time - lastTime > 0.12 {
            clearCandidate()
            calibrationSince = nil
        }
        lastTime = sample.time
        let quiet = sample.acceleration.magnitude < 0.3 * PhysicalMotionSample.standardGravity
            && sample.angularSpeed < 0.8
        guard let baseline else {
            if quiet {
                if calibrationSince == nil || calibrationGravity.map({ angle($0, sample.gravity) > 8 }) == true {
                    calibrationSince = sample.time
                    calibrationGravity = sample.gravity
                }
                if sample.time - (calibrationSince ?? sample.time) >= 0.4 {
                    self.baseline = sample.gravity
                    lastUprightAt = sample.time
                }
            } else { calibrationSince = nil }
            return false
        }
        let tilt = angle(baseline, sample.gravity)
        if !isArmed {
            // Staying on its side never retriggers. Stand it up and let it settle.
            if tilt < 25 && quiet {
                if uprightSince == nil { uprightSince = sample.time }
                if sample.time >= cooldownUntil, sample.time - (uprightSince ?? sample.time) >= 0.6 {
                    isArmed = true
                    lastUprightAt = sample.time
                }
            } else { uprightSince = nil }
            return false
        }
        if tilt < 25 {
            lastUprightAt = sample.time
            tippedSince = nil
        }
        if sample.angularSpeed >= 1.2 { fastRotationAt = sample.time }
        guard let departure = lastUprightAt, sample.time - departure <= 0.7,
              let rotation = fastRotationAt, sample.time - rotation <= 0.7,
              tilt >= 60 else { tippedSince = nil; return false }
        if tippedSince == nil { tippedSince = sample.time }
        guard sample.time - (tippedSince ?? sample.time) >= 0.10 else { return false }
        isArmed = false
        cooldownUntil = sample.time + Self.cooldown
        clearCandidate()
        return true
    }

    private mutating func clearCandidate() {
        lastUprightAt = nil
        fastRotationAt = nil
        tippedSince = nil
        uprightSince = nil
    }
}
