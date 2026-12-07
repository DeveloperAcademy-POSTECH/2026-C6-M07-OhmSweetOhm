// SpeechUtteranceBuffer.swift
// 계속 누적되는 음성 인식 결과에서 아직 전달하지 않은 부분을 꺼냅니다.
// 인식기가 앞부분을 수정한 경우에는 잘못된 중간 글자부터 자르지 않고 수정된 문장 전체를 유지합니다.
// preview는 읽기만 하고, take는 전달한 위치를 기록합니다.

import Foundation

/// 새 전사나 실제 음성이 추가되면 0.5초 무발화 경계를 다시 계산한다.
nonisolated enum SpeechCompletionPolicy {
    static let quietInterval: TimeInterval = 0.5
    static let maximumVoiceWait: TimeInterval = 1.5
    enum State: Equatable { case waitingForTranscript, waitingForVoice, ready, transcriptFallback }

    static func state(lastTranscriptAt: TimeInterval, lastVoiceAt: TimeInterval?,
                      isSpeaking: Bool, canCommit: Bool, at time: TimeInterval) -> State {
        let stableFor = max(0, time - lastTranscriptAt)
        guard stableFor >= quietInterval else { return .waitingForTranscript }
        if !isSpeaking, remainingDelay(lastTranscriptAt: lastTranscriptAt, lastVoiceAt: lastVoiceAt, at: time) == 0 {
            return .ready
        }
        // 소리 크기만으로는 말소리와 일정한 배경음을 구분할 수 없다. 확정 가능한 전사가
        // 충분히 오래 그대로면 VAD의 영구 대기를 우회한다. 새 전사는 기한을 재설정한다.
        if canCommit, stableFor >= maximumVoiceWait { return .transcriptFallback }
        return .waitingForVoice
    }

    static func remainingDelay(lastTranscriptAt: TimeInterval, lastVoiceAt: TimeInterval?,
                               at time: TimeInterval) -> TimeInterval {
        max(0, max(lastTranscriptAt, lastVoiceAt ?? lastTranscriptAt) + quietInterval - time)
    }
}

/// Speech partial results contain the entire current recognition session.
nonisolated struct SpeechUtteranceBuffer {
    private var delivered = ""

    func preview(_ transcript: String) -> String? {
        previewComplete(transcript).map { String($0.suffix(800)) }
    }

    /// Full diary transcript; the short preview above remains for live reactions.
    func previewComplete(_ transcript: String) -> String? {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != delivered else { return nil }
        let content = text.filter { !$0.isWhitespace && !$0.isPunctuation }
        let deliveredContent = delivered.filter { !$0.isWhitespace && !$0.isPunctuation }
        // The modern recognizer revises spacing and appends punctuation after commit.
        // Those edits are not another spoken utterance.
        guard delivered.isEmpty || content != deliveredContent else { return nil }
        let utterance: String
        if !delivered.isEmpty, text.hasPrefix(delivered) {
            utterance = String(text.dropFirst(delivered.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if !deliveredContent.isEmpty, content.hasPrefix(deliveredContent) {
            var consumed = 0
            var boundary = text.startIndex
            for character in text {
                boundary = text.index(after: boundary)
                if !character.isWhitespace && !character.isPunctuation { consumed += 1 }
                if consumed == deliveredContent.count { break }
            }
            utterance = String(text[boundary...]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        } else {
            // The recognizer can revise earlier words. Keep a complete phrase
            // rather than cutting in the middle of the corrected Korean text.
            utterance = text
        }
        guard utterance.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return utterance
    }

    mutating func take(_ transcript: String) -> String? {
        let result = preview(transcript)
        delivered = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    mutating func reset() { delivered = "" }
}
