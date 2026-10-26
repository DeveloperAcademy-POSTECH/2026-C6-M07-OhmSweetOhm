import Foundation

/// Speech partial results contain the entire current recognition session.
nonisolated struct OSOSpeechUtteranceBuffer {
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
        return utterance.isEmpty ? nil : String(utterance.suffix(800))
    }

    mutating func take(_ transcript: String) -> String? {
        let result = preview(transcript)
        delivered = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    mutating func reset() { delivered = "" }
}
