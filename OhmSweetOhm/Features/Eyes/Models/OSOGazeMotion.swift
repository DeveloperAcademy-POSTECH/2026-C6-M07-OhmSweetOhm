import Foundation
import CoreGraphics

/// Camera samples select a target; display frames move the eyes independently.
nonisolated struct OSOGazeMotion {
    enum Phase { case searching, acquiring, pursuing, fixating, holding, returning }

    private(set) var offset: CGSize = .zero
    private(set) var phase: Phase = .searching
    private var target: CGSize = .zero
    private var previousSample: CGSize?
    private var targetSpeed: Double = 0
    private var isPursuing = false
    private var lastSeen: TimeInterval?
    private var lastFrame: TimeInterval?
    private var nextDartTime: TimeInterval = 0
    private var transition: Transition?

    private let startPursuitDistance: CGFloat = 8
    private let stopPursuitDistance: CGFloat = 3
    private let lostTargetHold: TimeInterval = 0.9

    private struct Transition {
        let origin: CGSize
        let destination: CGSize
        let start: TimeInterval
        let duration: TimeInterval
    }

    mutating func receive(_ sample: CGSize, at time: TimeInterval) {
        let isNewTarget = lastSeen == nil || phase == .returning
            || time - (lastSeen ?? time) >= lostTargetHold
        let sampleInterval = min(max(time - (lastSeen ?? time), 0.001), 0.2)
        lastSeen = time
        if isNewTarget {
            previousSample = sample
            targetSpeed = 0
            target = sample
            isPursuing = false
            beginTransition(to: sample, at: time, duration: 0.10, phase: .acquiring)
            nextDartTime = time + 0.25
            return
        }

        if let previousSample {
            let speed = Double(distance(previousSample, sample)) / sampleInterval
            targetSpeed += (speed - targetSpeed) * (1 - exp(-sampleInterval / 0.10))
        }
        previousSample = sample

        // Stronger smoothing for a resting hand, less lag for deliberate motion.
        let responsiveness = min(targetSpeed / 700, 1)
        let measurementTime = 0.085 - 0.060 * responsiveness
        target = interpolate(target, sample, 1 - exp(-sampleInterval / measurementTime))
        guard phase != .acquiring else { return }
        if distance(offset, target) > 75, time >= nextDartTime {
            beginTransition(to: target, at: time, duration: 0.085, phase: .acquiring)
            nextDartTime = time + 0.25
        }
    }

    mutating func advance(to time: TimeInterval) -> CGSize {
        let dt = min(max(time - (lastFrame ?? time), 0), 0.05)
        lastFrame = time
        guard let lastSeen else { return offset }
        let missingDuration = time - lastSeen

        if missingDuration >= lostTargetHold, phase != .returning, phase != .searching {
            isPursuing = false
            beginTransition(to: .zero, at: time, duration: 0.55, phase: .returning)
        }
        if let transition {
            let progress = min(max((time - transition.start) / transition.duration, 0), 1)
            let eased = progress * progress * (3 - 2 * progress)
            offset = interpolate(transition.origin, transition.destination, eased)
            if progress >= 1 {
                offset = transition.destination
                self.transition = nil
                if phase == .returning {
                    self.lastSeen = nil
                    previousSample = nil
                    targetSpeed = 0
                    phase = .searching
                } else {
                    isPursuing = distance(offset, target) > startPursuitDistance
                    phase = isPursuing ? .pursuing : .fixating
                }
            }
            return offset
        }

        if missingDuration > 0.18 {
            phase = .holding
            return offset
        }
        let error = distance(offset, target)
        // Different start/stop thresholds avoid repeated restarts near a boundary.
        if isPursuing {
            if error <= stopPursuitDistance { isPursuing = false }
        } else if error > startPursuitDistance {
            isPursuing = true
        }
        guard isPursuing else {
            phase = .fixating
            return offset
        }

        phase = .pursuing
        let responsiveness = min(targetSpeed / 700, 1)
        let pursuitTime = 0.10 - 0.065 * responsiveness
        offset = interpolate(offset, target, 1 - exp(-dt / pursuitTime))
        return offset
    }

    mutating func reset() { self = OSOGazeMotion() }

    private mutating func beginTransition(to destination: CGSize, at time: TimeInterval, duration: TimeInterval, phase: Phase) {
        transition = Transition(origin: offset, destination: destination, start: time, duration: duration)
        self.phase = phase
    }

    private func interpolate(_ from: CGSize, _ to: CGSize, _ amount: Double) -> CGSize {
        CGSize(width: from.width + (to.width - from.width) * amount,
               height: from.height + (to.height - from.height) * amount)
    }

    private func distance(_ first: CGSize, _ second: CGSize) -> CGFloat {
        hypot(first.width - second.width, first.height - second.height)
    }
}
