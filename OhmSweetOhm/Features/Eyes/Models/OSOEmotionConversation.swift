import Foundation

/// Short-lived context for the current attached-mode visit; never written to disk.
nonisolated struct OSOEmotionConversation {
    struct Turn: Encodable {
        var utterance: String
        var petReaction: String?
    }
    private struct Entry {
        let id: UInt64
        var time: TimeInterval
        var turn: Turn
    }
    private var entries: [Entry] = []

    mutating func record(id: UInt64, text: String, at time: TimeInterval) {
        entries.removeAll { time - $0.time > 30 }
        if let index = entries.firstIndex(where: { $0.id == id }) {
            entries[index].turn.utterance = String(text.suffix(140))
            entries[index].time = time
        } else {
            entries.append(Entry(id: id, time: time, turn: Turn(utterance: String(text.suffix(140)))))
        }
        entries = Array(entries.suffix(4))
    }

    mutating func noteReaction(_ emotion: OSOEmotion, for id: UInt64) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].turn.petReaction = emotion.modelName
    }

    func previousTurns(excluding id: UInt64?, at time: TimeInterval) -> [Turn] {
        Array(entries.filter { $0.id != id && time - $0.time <= 30 }.suffix(3).map(\.turn))
    }

    mutating func reset() { entries.removeAll() }
}

nonisolated enum OSOSpeechPhrasePolicy {
    /// Explicit character interaction: available even without Gemini/network.
    static func immediateEmotion(_ text: String) -> OSOEmotion? {
        let compact = text.precomposedStringWithCanonicalMapping.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        return compact.contains("궁디팡팡") ? .happy : nil
    }

    static func canCommit(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !text.isEmpty else { return false }
        let lastWord = text.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? text
        let fragments = ["그런데", "하지만", "그래서", "아니", "정말", "같이", "나는", "너는", "너", "안", "못"]
        let connectors = ["는데", "지만", "다고", "라고", "하려고", "하려면", "한다면"]
        return !fragments.contains(lastWord) && !connectors.contains { text.hasSuffix($0) }
    }

    static func canReactEarly(_ text: String) -> Bool {
        let compact = text.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation }
        return ["안녕", "안녕하세요", "하이", "hi", "hello", "고마워", "고마워요", "잘했어", "사랑해", "놀자"].contains(compact)
    }
}
