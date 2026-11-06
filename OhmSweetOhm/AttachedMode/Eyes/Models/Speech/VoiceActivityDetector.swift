// VoiceActivityDetector.swift
// 마이크 소리 크기로 사용자가 말하기 시작하거나 멈춘 시점을 추정합니다.
// 단어의 의미를 인식하는 기능은 아니며, 주변 소음 수준을 천천히 보정합니다.
// 시작·종료 기준을 다르게 두어 짧은 잡음과 단어 사이의 침묵에 상태가 흔들리지 않도록 합니다.

import Foundation

/// Local energy-based activity detection, not speech recognition. Hysteresis
/// rejects short clicks and keeps attention through pauses between words.
nonisolated struct VoiceActivityDetector {
    private(set) var isSpeaking = false
    private var noiseFloor: Double = -60
    private var candidateSince: TimeInterval?
    var detectedSpeechStart: TimeInterval? {
        if isSpeaking {
            return candidateSince
        }
        return nil
    }
    var detectedSpeechEnd: TimeInterval? { lastVoiceAt }
    private var lastVoiceAt: TimeInterval?
    private var lastSampleAt: TimeInterval?

    mutating func receive(decibels: Double, at time: TimeInterval) -> Bool? {
        guard decibels.isFinite else { return nil }
        let dt = min(max(time - (lastSampleAt ?? time), 0), 0.1)
        lastSampleAt = time
        let startThreshold = max(-44, noiseFloor + 12)
        let endThreshold = max(-50, noiseFloor + 6)
        if !isSpeaking, decibels < startThreshold {
            noiseFloor += (max(-80, decibels) - noiseFloor) * (1 - exp(-dt / 2))
        }
        let threshold: Double
        if isSpeaking {
            threshold = endThreshold
        } else {
            threshold = startThreshold
        }
        if decibels >= threshold {
            lastVoiceAt = time
            if !isSpeaking {
                if candidateSince == nil { candidateSince = time }
                if time - (candidateSince ?? time) >= 0.10 {
                    isSpeaking = true
                    return true
                }
            }
        } else if !isSpeaking {
            candidateSince = nil
        } else if time - (lastVoiceAt ?? time) >= 0.45 {
            isSpeaking = false
            candidateSince = nil
            return false
        }
        return nil
    }
}

/// A live microphone envelope, independent of transcription or emotion inference.
/// Smooth both the microphone envelope and the final scale to soften syllable edges.
nonisolated struct SpeechEyeEnvelope {
    private var amplitude = 0.0
    private var engagement = 0.0
    private var previousTime: TimeInterval?
    private(set) var scale = 1.0

    mutating func receive(decibels: Double, speaking: Bool, at time: TimeInterval) -> Double {
        guard decibels.isFinite, time.isFinite else { return scale }
        let dt = min(max(time - (previousTime ?? (time - 0.02)), 0), 0.1)
        previousTime = time
        let level = speaking ? min(max((decibels + 52) / 36, 0), 1) : 0
        amplitude += (level - amplitude) * (1 - exp(-dt / (level > amplitude ? 0.14 : 0.28)))
        engagement += ((speaking ? 1.0 : 0) - engagement) * (1 - exp(-dt / 0.18))
        let expressiveScale = 0.96 + 0.12 * pow(amplitude, 0.85)
        let target = 1 + engagement * (expressiveScale - 1)
        scale += (target - scale) * (1 - exp(-dt / 0.10))
        return scale
    }
}
