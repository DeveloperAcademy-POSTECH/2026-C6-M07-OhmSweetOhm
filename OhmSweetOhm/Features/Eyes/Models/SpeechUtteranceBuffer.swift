// SpeechUtteranceBuffer.swift
// 계속 누적되는 음성 인식 결과에서 아직 전달하지 않은 부분을 꺼냅니다.
// 인식기가 앞부분을 수정한 경우에는 잘못된 중간 글자부터 자르지 않고 수정된 문장 전체를 유지합니다.
// preview는 읽기만 하고, take는 전달한 위치를 기록합니다.

import Foundation

/// Speech partial results contain the entire current recognition session.
nonisolated struct SpeechUtteranceBuffer {
    private var delivered = ""

    func preview(_ transcript: String) -> String? {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != delivered else { return nil }
        let utterance: String
        if !delivered.isEmpty, text.hasPrefix(delivered) {
            utterance = String(text.dropFirst(delivered.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            // The recognizer can revise earlier words. Keep a complete phrase
            // rather than cutting in the middle of the corrected Korean text.
            utterance = text
        }
        if utterance.isEmpty {
            return nil
        }
        return String(utterance.suffix(800))
    }

    mutating func take(_ transcript: String) -> String? {
        let result = preview(transcript)
        delivered = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    mutating func reset() { delivered = "" }
}
