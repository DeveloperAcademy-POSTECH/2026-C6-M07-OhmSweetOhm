// ListeningCueScheduler.swift
// 문장 경계와 말이 멈추는 순간에 경청 동작·확인음을 허용할지 판단합니다.
// 반복 타이머로 반응하지 않고 새 발화의 기회를 한 번 소비합니다.
// 기회가 오래됐으면 버립니다. 만료 시간과 재생 간격은 늦거나 반복적인 반응을 막습니다.

import Foundation

/// Opportunities expire rather than waiting in a periodic animation queue.
nonisolated struct ListeningCueScheduler {
    private var text = ""
    private var textVersion: UInt64 = 0
    private var lastCuedVersion: UInt64 = 0
    private var opportunity: (due: TimeInterval, expires: TimeInterval)?
    private var lastCueAt: TimeInterval = -.infinity

    mutating func observeSpeech(_ active: Bool, at time: TimeInterval) {
        if active {
            opportunity = nil
        } else {
            if textVersion > lastCuedVersion { offer(at: time + 0.12) }
        }
    }

    mutating func observeTranscript(_ value: String, isFinal: Bool, at time: TimeInterval) {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != text else { return }
        text = value
        textVersion &+= 1
        // A boundary cue conveys receipt, never agreement with unfinished content.
        let boundary = ["어", "요", "다", "고", "는데", "지만", "서", ".", ",", "?", "!"].contains { value.hasSuffix($0) }
        opportunity = nil
        if isFinal || boundary { offer(at: time + 0.2) }
    }

    mutating func invalidateTranscript() { opportunity = nil }

    mutating func takeOpportunity(at time: TimeInterval) -> Bool {
        guard let opportunity, time >= opportunity.due else { return false }
        self.opportunity = nil
        guard time <= opportunity.expires, time - lastCueAt >= 3,
              textVersion > lastCuedVersion else { return false }
        return true
    }

    mutating func didPerform(at time: TimeInterval) {
        lastCueAt = time
        lastCuedVersion = textVersion
    }

    private mutating func offer(at time: TimeInterval) {
        opportunity = (time, time + 0.8)
    }
}

/// One acknowledgement at the first pause of a conversation, never on a timer.
/// Requires recognized speech so a noise-only VAD event cannot make a sound.
nonisolated struct ListeningSoundPolicy {
    private var speaking = false
    private var text = ""
    private var lastInputAt: TimeInterval = -.infinity
    private var lastTranscriptAt: TimeInterval = -.infinity
    private var quietSince: TimeInterval?
    private var pending = true
    private var hasTranscript = false
    private var heardVoice = false
    private var lastPlayedAt: TimeInterval = -.infinity

    mutating func observeSpeech(_ active: Bool, at time: TimeInterval) {
        speaking = active
        if active {
            if time - lastInputAt >= 8 { pending = true; hasTranscript = false; text = "" }
            heardVoice = true
            quietSince = nil
        } else { quietSince = time }
        lastInputAt = time
    }

    mutating func observeTranscript(_ value: String, at time: TimeInterval) {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != text else { return }
        if time - lastInputAt >= 8 { pending = true; hasTranscript = false; heardVoice = false }
        text = value
        hasTranscript = true
        lastTranscriptAt = time
        lastInputAt = time
        if !speaking, quietSince == nil { quietSince = time }
    }

    mutating func takeOpportunity(at time: TimeInterval) -> Bool {
        guard pending, let quietSince, !speaking else { return false }
        // Expire rather than playing a stale acknowledgement after an animation.
        if time - quietSince > 1.2 { pending = false; return false }
        guard heardVoice, hasTranscript, time - quietSince >= 0.12,
              time - lastTranscriptAt <= 2, time - lastPlayedAt >= 12 else { return false }
        pending = false
        lastPlayedAt = time
        return true
    }

    mutating func invalidate() { pending = false }
}
