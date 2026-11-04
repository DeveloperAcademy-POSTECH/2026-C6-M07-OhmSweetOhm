// IdleVoiceSchedule.swift
// 아무 반응도 하지 않는 Idle 시간이 3초 이어졌을 때 짧은 호출음을 한 번 허용합니다.
// 대화·다른 표정·설정 화면 등으로 Idle 조건이 끊기면 시간을 초기화합니다. 밀린 소리를 나중에 몰아서 내지 않습니다.
// 실제 음성 재생은 IdleVoicePlayer가 담당합니다. 시간과 간격을 입력받아 기기 없이도 규칙을 검사할 수 있습니다.

import Foundation

nonisolated enum IdleVoicePhrase: String, CaseIterable {
    case yangpa = "양파?"
    case paka = "파카?"

    var resource: String {
        switch self {
        case .yangpa: return "YampacaIdle_yangpa"
        case .paka: return "YampacaIdle_paka"
        }
    }
}

nonisolated struct IdleVoiceSchedule {
    static let interval: TimeInterval = 3
    private(set) var nextVoiceAt: TimeInterval?
    private(set) var isUserSpeaking = false

    mutating func observeUserSpeech(_ speaking: Bool) {
        isUserSpeaking = speaking
        nextVoiceAt = nil
    }

    mutating func observeTranscript() {
        // Quiet speech can produce a transcript without crossing the VAD threshold.
        // Even a brief utterance between scheduler ticks starts a fresh idle wait.
        nextVoiceAt = nil
    }

    mutating func takeOpportunity(at time: TimeInterval, canSpeak: Bool) -> Bool {
        guard time.isFinite else { return false }
        if !canSpeak || isUserSpeaking {
            nextVoiceAt = nil
            return false
        }
        if let nextVoiceAt {
            if time >= nextVoiceAt {
                reset()
                return true
            }
            return false
        }
        nextVoiceAt = time + Self.interval
        return false
    }

    mutating func reset() {
        nextVoiceAt = nil
        isUserSpeaking = false
    }
}
