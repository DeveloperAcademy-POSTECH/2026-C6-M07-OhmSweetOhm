// IdleVoiceChecks.swift
// Idle 8초 대기, 재생 완료 후 새 대기, 대화 중 초기화와 밀린 음성 방지를 검사합니다.

import Foundation

@main
struct IdleVoiceChecks {
    static func main() {
        precondition(Set(IdleVoicePhrase.allCases.map(\.rawValue)) == Set(["양파?", "파카?"]))
        var schedule = IdleVoiceSchedule()
        precondition(!schedule.takeOpportunity(at: 0, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 7.99, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 8, canSpeak: true))

        // 음성이 끝나고 Idle로 돌아온 뒤 다시 8초를 기다립니다.
        precondition(!schedule.takeOpportunity(at: 8.2, canSpeak: false))
        precondition(!schedule.takeOpportunity(at: 9, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 16.99, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 17, canSpeak: true))

        // 사용자가 말하거나 다른 반응이 나오면 기존 대기를 초기화합니다.
        precondition(!schedule.takeOpportunity(at: 20, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 22.9, canSpeak: false))
        precondition(schedule.nextVoiceAt == nil)
        precondition(!schedule.takeOpportunity(at: 30, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 37.99, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 38, canSpeak: true))

        precondition(!schedule.takeOpportunity(at: 40, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 200, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 200, canSpeak: true))
        precondition(schedule.nextVoiceAt == 208)
        schedule.reset()
        precondition(!schedule.takeOpportunity(at: .nan, canSpeak: true))
        precondition(schedule.nextVoiceAt == nil)
        checkUserListening()
        print("PASS: idle voices wait 8 seconds, reset on interruptions, and never replay missed intervals")
    }

    static func checkUserListening() {
        var schedule = IdleVoiceSchedule()
        precondition(!schedule.takeOpportunity(at: 0, canSpeak: true))
        schedule.observeUserSpeech(true)
        // Speech suppression holds independently of other UI playback conditions.
        for time in stride(from: 3.0, through: 30.0, by: 0.2) {
            precondition(!schedule.takeOpportunity(at: time, canSpeak: true))
        }
        schedule.observeUserSpeech(false)
        precondition(!schedule.takeOpportunity(at: 31, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 38.99, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 39, canSpeak: true))

        precondition(!schedule.takeOpportunity(at: 40, canSpeak: true))
        // A soft utterance detected only by transcription cancels an imminent call.
        schedule.observeTranscript()
        precondition(!schedule.takeOpportunity(at: 42.99, canSpeak: true))
        precondition(!schedule.takeOpportunity(at: 50.98, canSpeak: true))
        precondition(schedule.takeOpportunity(at: 50.99, canSpeak: true))

        precondition(!schedule.takeOpportunity(at: 60, canSpeak: true))
        // Both speech events may arrive between two 200ms playback checks.
        schedule.observeUserSpeech(true)
        schedule.observeUserSpeech(false)
        precondition(!schedule.takeOpportunity(at: 63, canSpeak: true))
        precondition(schedule.nextVoiceAt == 71)
        schedule.observeUserSpeech(true)
        schedule.reset()
        precondition(!schedule.isUserSpeaking && schedule.nextVoiceAt == nil)
    }
}
