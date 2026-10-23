import Foundation

/// Device axes: +x right, +y toward the top, +z out of the screen.
/// All acceleration values below are m/s², not raw accelerometer g values.
nonisolated struct OSOMotionVector: Sendable {
    var x: Double
    var y: Double
    var z: Double
    static let zero = Self(x: 0, y: 0, z: 0)
    var magnitude: Double { sqrt(x * x + y * y + z * z) }
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    func dot(_ other: Self) -> Double { x * other.x + y * other.y + z * other.z }
}

nonisolated struct OSOPhysicalMotionSample: Sendable {
    static let standardGravity = 9.80665
    let time: TimeInterval
    let acceleration: OSOMotionVector
    let gravity: OSOMotionVector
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

/// Three distinct strong acceleration pulses within 700 ms. A single impact,
/// gravity alone, or rotation alone cannot qualify. No network/model dependency.
nonisolated struct OSOShakeDetector {
    static let reactionProtection: TimeInterval = 4.3
    static let cooldown: TimeInterval = 4.5
    private static let strong = 1.35 * OSOPhysicalMotionSample.standardGravity
    private static let release = 0.55 * OSOPhysicalMotionSample.standardGravity
    private var lastTime: TimeInterval?
    private var pulseTimes: [TimeInterval] = []
    private var pulseIsHigh = false
    private var strongDuration: TimeInterval = 0
    private var previousWasStrong = false
    private var cooldownUntil: TimeInterval = -.infinity
    private var isArmed = true
    private var quietSince: TimeInterval?

    mutating func receive(_ sample: OSOPhysicalMotionSample) -> Bool {
        guard sample.isValid else { clearCandidate(); lastTime = nil; return false }
        if let lastTime, sample.time <= lastTime { return false }
        let dt = sample.time - (lastTime ?? sample.time)
        lastTime = sample.time
        if dt > 0.12 { clearCandidate(); quietSince = nil }
        let strength = sample.acceleration.magnitude

        if !isArmed {
            // Require a settled phone as well as elapsed cooldown. Continuous
            // shaking never loops/restarts the dizzy animation.
            if strength < 0.3 * OSOPhysicalMotionSample.standardGravity && sample.angularSpeed < 0.8 {
                if quietSince == nil { quietSince = sample.time }
                if sample.time >= cooldownUntil, sample.time - (quietSince ?? sample.time) >= 0.6 {
                    isArmed = true
                }
            } else { quietSince = nil }
            return false
        }

        if let first = pulseTimes.first, sample.time - first > 0.7 { clearCandidate() }
        let isStrong = strength >= Self.strong
        if isStrong && previousWasStrong && dt <= 0.12 { strongDuration += dt }
        previousWasStrong = isStrong
        if strength < Self.release { pulseIsHigh = false }
        if isStrong && !pulseIsHigh {
            pulseIsHigh = true
            if sample.time - (pulseTimes.last ?? -.infinity) >= 0.06 {
                pulseTimes.append(sample.time)
            }
        }
        guard pulseTimes.count >= 3, strongDuration >= 0.08 else { return false }
        clearCandidate()
        isArmed = false
        quietSince = nil
        cooldownUntil = sample.time + Self.cooldown
        return true
    }

    private mutating func clearCandidate() {
        pulseTimes.removeAll(keepingCapacity: true)
        pulseIsHigh = false
        strongDuration = 0
        previousWasStrong = false
    }
}
