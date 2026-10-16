import Foundation
import CoreGraphics

/// A continuous gaze motor; camera samples update its target, not the rendered eyes.
nonisolated struct OSOGazeMotion {
    enum Phase { case searching, acquiring, pursuing, fixating, holding, returning }

    private(set) var offset: CGSize = .zero
    private(set) var phase: Phase = .searching
    private var target: CGSize = .zero
    private var lastSeen: TimeInterval?
    private var lastFrame: TimeInterval?
    private var nextDartTime: TimeInterval = 0
    private var transition: Transition?

    private struct Transition {
        let origin: CGSize
        let destination: CGSize
        let start: TimeInterval
        let duration: TimeInterval
    }

    mutating func receive(_ sample: CGSize, at time: TimeInterval) {
        let isNewTarget = lastSeen == nil || time - (lastSeen ?? time) >= 0.6
        let sampleInterval = min(max(time - (lastSeen ?? time), 0.001), 0.2)
        lastSeen = time
        if isNewTarget {
            target = sample
            beginTransition(to: sample, at: time, duration: 0.10, phase: .acquiring)
            nextDartTime = time + 0.25
            return
        }

        // Filter measurements in time, so inference frame-rate changes do not
        // alter the character's responsiveness.
        let alpha = 1 - exp(-sampleInterval / 0.045)
        target = interpolate(target, sample, alpha)
        if phase == .acquiring { return }
        let error = distance(offset, target)
        if error > 75, time >= nextDartTime {
            beginTransition(to: target, at: time, duration: 0.085, phase: .acquiring)
            nextDartTime = time + 0.25
        } else if error > 5 {
            phase = .pursuing
        }
    }

    mutating func advance(to time: TimeInterval) -> CGSize {
        let dt = min(max(time - (lastFrame ?? time), 0), 0.05)
        lastFrame = time
        guard let lastSeen else { return offset }
        let missingDuration = time - lastSeen

        if missingDuration >= 0.6, phase != .returning, phase != .searching {
            beginTransition(to: .zero, at: time, duration: 0.4, phase: .returning)
        }
        if let transition {
            let progress = min(max((time - transition.start) / transition.duration, 0), 1)
            // Accelerate and decelerate without a spring or overshoot.
            let eased = progress * progress * (3 - 2 * progress)
            offset = interpolate(transition.origin, transition.destination, eased)
            if progress >= 1 {
                self.transition = nil
                if phase == .returning {
                    self.lastSeen = nil
                    phase = .searching
                } else {
                    phase = distance(offset, target) <= 5 ? .fixating : .pursuing
                }
            }
            return offset
        }

        if missingDuration > 0.18 {
            phase = .holding
            return offset
        }
        if distance(offset, target) <= 5 {
            // Hold the rendered position. Slow real motion still accumulates
            // against this fixed position until it exceeds the dead zone.
            phase = .fixating
        } else {
            phase = .pursuing
            offset = interpolate(offset, target, 1 - exp(-dt / 0.055))
        }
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
