// GazeMotion.swift
// 카메라 목표 좌표를 부드러운 눈동자 이동으로 바꿉니다.
// 목표 발견·추적·고정·유실 후 복귀 상태를 구분하며 화면 프레임마다 위치를 갱신합니다.
// 경청 시선과 자율 시선도 포함합니다. 시간 간격 보정과 보간 수식은 움직임 속도에 영향을 줍니다.

import Foundation
import CoreGraphics

/// Listening changes only the pupils' offset, never the eye shape or eyelids.
nonisolated enum ListeningGaze {
    static func offset(from gaze: CGSize, attention: CGFloat, listening: CGFloat,
                       at time: TimeInterval, tracksPerson: Bool = false) -> CGSize {
        let weight = min(max(listening, 0), 1)
        // Listening keeps eye contact with a visible face instead of flattening
        // camera tracking back to the middle of the screen.
        let focus = min(max(tracksPerson ? attention : max(attention, weight), 0), 1)
        let t = time.isFinite ? time : 0
        return CGSize(width: gaze.width * (1 - focus) + 2.5 * sin(t * 2 * .pi / 5) * weight,
                      height: gaze.height * (1 - focus) + sin(t * 2 * .pi / 7.3) * weight)
    }
}

/// Camera samples select a target; display frames move the eyes independently.
nonisolated struct GazeMotion {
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
    private var spontaneous: Spontaneous?
    private var nextSpontaneousAt: TimeInterval?
    private let idleInterval: ClosedRange<TimeInterval>
    private let fixationInterval: ClosedRange<TimeInterval>

    init(idleInterval: ClosedRange<TimeInterval> = 4 ... 8,
         fixationInterval: ClosedRange<TimeInterval> = 9 ... 14) {
        self.idleInterval = idleInterval
        self.fixationInterval = fixationInterval
    }

    private struct Spontaneous {
        let origin: CGSize
        let destination: CGSize
        let start: TimeInterval
        let hold: TimeInterval
    }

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
            spontaneous = nil
            nextSpontaneousAt = nil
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
        // A fresh movement wins immediately over a brief habituation glance.
        if spontaneous != nil {
            if targetSpeed > 40 || distance(sample, target) > 12 {
                spontaneous = nil
                nextSpontaneousAt = nil
                beginTransition(to: target, at: time, duration: 0.10, phase: .acquiring)
            }
            return
        }
        guard phase != .acquiring else { return }
        if distance(offset, target) > 75, time >= nextDartTime {
            beginTransition(to: target, at: time, duration: 0.085, phase: .acquiring)
            nextDartTime = time + 0.25
        }
    }

    mutating func advance(to time: TimeInterval, allowsAutonomousMotion: Bool = true) -> CGSize {
        let dt = min(max(time - (lastFrame ?? time), 0), 0.05)
        lastFrame = time
        if !allowsAutonomousMotion {
            spontaneous = nil
            nextSpontaneousAt = nil
        }
        guard let lastSeen else {
            if allowsAutonomousMotion {
                advanceSpontaneous(at: time, anchor: .zero, interval: idleInterval)
            } else {
                offset = interpolate(offset, .zero, 1 - exp(-dt / 0.12))
            }
            return offset
        }
        let missingDuration = time - lastSeen

        if missingDuration >= lostTargetHold, phase != .returning, phase != .searching {
            isPursuing = false
            spontaneous = nil
            nextSpontaneousAt = nil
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
            spontaneous = nil
            nextSpontaneousAt = nil
            phase = .holding
            return offset
        }
        if spontaneous != nil, allowsAutonomousMotion {
            advanceSpontaneous(at: time, anchor: target, interval: fixationInterval)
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
            if allowsAutonomousMotion {
                advanceSpontaneous(at: time, anchor: target, interval: fixationInterval)
            }
            return offset
        }

        nextSpontaneousAt = nil
        phase = .pursuing
        let responsiveness = min(targetSpeed / 700, 1)
        let pursuitTime = 0.10 - 0.065 * responsiveness
        offset = interpolate(offset, target, 1 - exp(-dt / pursuitTime))
        return offset
    }

    mutating func reset() {
        self = GazeMotion(idleInterval: idleInterval, fixationInterval: fixationInterval)
    }

    private mutating func advanceSpontaneous(at time: TimeInterval, anchor: CGSize,
                                            interval: ClosedRange<TimeInterval>) {
        if nextSpontaneousAt == nil { nextSpontaneousAt = time + Double.random(in: interval) }
        if spontaneous == nil, time >= (nextSpontaneousAt ?? .infinity) {
            spontaneous = Spontaneous(
                origin: offset,
                destination: CGSize(width: min(max(anchor.width + CGFloat.random(in: -24 ... 24), -150), 150),
                                    height: min(max(anchor.height + CGFloat.random(in: -10 ... 10), -90), 90)),
                start: time, hold: Double.random(in: 0.45 ... 0.85))
        }
        guard let glance = spontaneous else { return }
        let elapsed = time - glance.start
        let returnStart = 0.16 + glance.hold
        if elapsed < 0.16 {
            let p = min(max(elapsed / 0.16, 0), 1)
            offset = interpolate(glance.origin, glance.destination, p * p * (3 - 2 * p))
        } else if elapsed < returnStart {
            offset = glance.destination
        } else if elapsed < returnStart + 0.32 {
            let p = (elapsed - returnStart) / 0.32
            offset = interpolate(glance.destination, anchor, p * p * (3 - 2 * p))
        } else {
            offset = anchor
            spontaneous = nil
            nextSpontaneousAt = time + Double.random(in: interval)
        }
    }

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
