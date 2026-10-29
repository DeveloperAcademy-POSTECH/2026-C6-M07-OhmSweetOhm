// IdleBlinkScheduler.swift
// 기본 눈 깜빡임 시점을 시선 이동과 말하기 상태에 맞춰 조정합니다.
// 말하기 시작 직후에는 잠깐 기다리고, 계속 움직이는 대상을 추적하더라도 깜빡임을 무한정 미루지 않습니다.
// 이 파일은 실행 시점만 판단하며 실제 눈 애니메이션은 표정 관리자가 재생합니다.

import Foundation

/// Coordinates spontaneous blinks with gaze without interrupting emotion sequences.
nonisolated struct IdleBlinkScheduler {
    private var nextBlinkTime: TimeInterval?
    private var lastBlinkTime: TimeInterval?
    private var settledBlinkTime: TimeInterval?
    private var isWaitingForFixation = false
    private let minimumBlinkInterval: TimeInterval = 2
    private let maximumMovementDeferral: TimeInterval = 0.45
    private var speechStartedAt: TimeInterval?

    mutating func observeSpeech(_ active: Bool, at time: TimeInterval) {
        if active {
            speechStartedAt = time
        } else {
            speechStartedAt = nil
        }
        // A gaze-settling blink should not compete with the listening onset.
        if active { settledBlinkTime = nil }
    }

    mutating func scheduleIfNeeded(at time: TimeInterval, interval: TimeInterval) {
        if nextBlinkTime == nil { nextBlinkTime = time + interval }
    }

    mutating func observe(
        _ phase: GazeMotion.Phase,
        at time: TimeInterval,
        blinkAfterSettling: Bool,
        settlingDelay: TimeInterval
    ) {
        switch phase {
        case .acquiring:
            isWaitingForFixation = true
            settledBlinkTime = nil
        case .fixating:
            if isWaitingForFixation, blinkAfterSettling {
                settledBlinkTime = time + settlingDelay
            }
            isWaitingForFixation = false
        case .pursuing:
            settledBlinkTime = nil
        case .holding, .returning, .searching:
            isWaitingForFixation = false
            settledBlinkTime = nil
        }
    }

    func shouldBlink(at time: TimeInterval, phase: GazeMotion.Phase) -> Bool {
        if let speechStartedAt, time - speechStartedAt < 0.6 { return false }
        guard let nextBlinkTime else { return false }
        var due = min(nextBlinkTime, settledBlinkTime ?? .infinity)
        if let lastBlinkTime { due = max(due, lastBlinkTime + minimumBlinkInterval) }
        guard time >= due else { return false }
        if phase == .acquiring || phase == .pursuing {
            // Continuous hand movement must not suppress blinking indefinitely.
            return time >= due + maximumMovementDeferral
        }
        return true
    }

    mutating func didBlink(at time: TimeInterval, nextInterval: TimeInterval) {
        lastBlinkTime = time
        nextBlinkTime = time + nextInterval
        settledBlinkTime = nil
        isWaitingForFixation = false
    }
}
