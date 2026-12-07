// EmotionConversation.swift
// 바뀌는 음성 인식 문장에서 안정된 구간을 찾고 짧은 대화 기록을 관리합니다.
// 인식 결과가 수정되거나 정정 표현이 나오면 예전 문장에 대한 판단을 무효화합니다.
// 인사·윙크 같은 로컬 표현 규칙도 포함합니다. 대화 기록은 메모리에만 유지하며 시간과 개수를 제한합니다.

import Foundation

/// Tracks an unchanged prefix across evolving recognition hypotheses. This is a
/// stability heuristic, not a claim that the recognized words are correct.
nonisolated struct ListeningSpeechFlow {
    private(set) var utteranceID: UInt64?
    private(set) var text = ""
    private var firstSeen: [TimeInterval] = []
    private var anchor: String?
    private var signaledTransitions = Set<String>()
    private var meaningBoundary = 0
    private(set) var invalidatesPresentedReaction = false

    mutating func observe(_ value: String, id: UInt64, at time: TimeInterval) -> Bool {
        let value = String(value.trimmingCharacters(in: .whitespacesAndNewlines).suffix(800))
        if utteranceID != id {
            utteranceID = id
            text = ""
            firstSeen = []
            anchor = nil
            signaledTransitions = []
            meaningBoundary = 0
        }
        invalidatesPresentedReaction = false
        guard value != text else { return false }
        let common = zip(text, value).prefix { $0 == $1 }.count
        var rewroteAnchor = false
        if let anchor {
            rewroteAnchor = !value.hasPrefix(anchor)
        }
        // Recompute positions when recognition moves or removes a boundary.
        meaningBoundary = 0
        firstSeen = Array(firstSeen.prefix(common)) + Array(repeating: time, count: value.count - common)
        text = value
        // These markers suspend a pending interpretation; they never assign mood.
        let markers = ["아니", "그게 아니라", "사실은", "정정", "잘못 말", "근데", "그런데", "하지만", "지금은", "이제는", "결국", "지만", "그러다", "반면", "다른 얘기"]
        var transition = false
        for marker in markers {
            var search = value.startIndex..<value.endIndex
            while let range = value.range(of: marker, range: search) {
                let key = "\(value.distance(from: value.startIndex, to: range.lowerBound)):\(marker)"
                meaningBoundary = max(meaningBoundary, value.distance(from: value.startIndex, to: range.upperBound))
                if signaledTransitions.insert(key).inserted {
                    transition = true
                    if ["아니", "그게 아니라", "사실은", "정정", "잘못 말"].contains(marker) {
                        invalidatesPresentedReaction = true
                    }
                }
                search = range.upperBound..<value.endIndex
            }
        }
        if rewroteAnchor || transition { anchor = nil }
        invalidatesPresentedReaction = invalidatesPresentedReaction || rewroteAnchor
        return rewroteAnchor || transition
    }

    func containsCurrentMeaning(_ candidate: String) -> Bool {
        candidate.count > meaningBoundary
    }

    func latestSegment(in candidate: String, after previous: String?) -> String {
        var submitted = 0
        if let previous {
            if candidate.hasPrefix(previous) {
                submitted = previous.count
            }
        }
        let offset = min(candidate.count, max(meaningBoundary, submitted))
        return String(candidate.dropFirst(offset)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func stableCandidate(at time: TimeInterval) -> String? {
        let count = firstSeen.prefix { time - $0 >= EmotionTiming.listeningStability }.count
        var stable = String(text.prefix(count))
        if count < text.count {
            let next = text[text.index(text.startIndex, offsetBy: count)]
            if !next.isWhitespace && !next.isPunctuation,
               stable.last?.isWhitespace == false {
                if let lastSpace = stable.lastIndex(where: \.isWhitespace) {
                    stable = String(stable[..<lastSpace])
                } else {
                    stable = ""
                }
            }
        }
        // Consider complete words with predicate/boundary cues, including clauses
        // which can carry meaning while a longer sentence continues.
        let expression = #"\S+(?:어|아|워|뻐|퍼|나|레|해|돼|요|다|고|서|데|지|네|야|죠|까|니|지만|거든)[.!?。！？,，…]*(?=\s|$)|[^.!?]+[.!?]"#
        guard let regex = try? NSRegularExpression(pattern: expression),
              !stable.isEmpty else { return nil }
        for match in regex.matches(in: stable, range: NSRange(stable.startIndex..., in: stable)).reversed() {
            guard let range = Range(match.range, in: stable) else { continue }
            let candidate = String(stable[..<range.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.count >= 2, containsCurrentMeaning(candidate),
               SpeechPhrasePolicy.canInterpretDuringSpeech(candidate) { return candidate }
        }
        return nil
    }

    mutating func anchorSubmitted(_ value: String) { anchor = value }

    func preserves(_ value: String, id: UInt64) -> Bool {
        // A new phrase alone is not a contradiction. A new eligible request or
        // an explicit transition invalidates the old ticket in the controller.
        utteranceID != id || text.hasPrefix(value)
    }
}

/// Bounded session memory. Only current AI decisions may update the summary.
nonisolated struct StoryConversation {
    struct Snapshot: Encodable {
        let summary: String
        let recentTurns: [String]
    }
    private struct Entry { let id: UInt64; var text: String; var time: TimeInterval }
    private var entries: [Entry] = []
    private var summary = ""
    private var updatedAt: TimeInterval?

    mutating func record(id: UInt64, text: String, at time: TimeInterval) {
        if let updatedAt, time - updatedAt > 600 { self = Self() }
        entries.removeAll { time - $0.time > 600 }
        let text = String(text.suffix(800))
        if let index = entries.firstIndex(where: { $0.id == id }) {
            if entries[index].text != text { summary = "" }
            entries[index] = Entry(id: id, text: text, time: time)
        } else {
            entries.append(Entry(id: id, text: text, time: time))
        }
        if ["아니", "사실은", "정정", "잘못 말", "그게 아니라"].contains(where: text.contains) { summary = "" }
        entries = Array(entries.suffix(8))
        updatedAt = time
    }

    mutating func updateSummary(_ value: String, at time: TimeInterval) {
        summary = String(value.prefix(480))
        updatedAt = time
    }

    mutating func invalidateSummary() { summary = "" }

    func snapshot(excluding id: UInt64?, at time: TimeInterval) -> Snapshot {
        guard let updatedAt, time - updatedAt <= 600 else { return Snapshot(summary: "", recentTurns: []) }
        var recentTurns: [String] = []
        for entry in entries {
            if entry.id != id && time - entry.time <= 600 {
                recentTurns.append(entry.text)
            }
        }
        return Snapshot(summary: summary, recentTurns: recentTurns)
    }
}

/// Short-lived context for the current attached-mode visit; never written to disk.
nonisolated struct EmotionConversation {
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

    mutating func noteReaction(_ emotion: Emotion, for id: UInt64) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].turn.petReaction = emotion.modelName
    }

    func previousTurns(excluding id: UInt64?, at time: TimeInterval) -> [Turn] {
        var turns: [Turn] = []
        for entry in entries {
            if entry.id != id && time - entry.time <= 30 {
                turns.append(entry.turn)
            }
        }
        return Array(turns.suffix(3))
    }

    mutating func reset() { entries.removeAll() }
}

nonisolated enum SpeechPhrasePolicy {
    static func isImmediateGreeting(_ text: String) -> Bool {
        // Match complete greeting words, not words such as 하이킹 or 안녕히.
        let pattern = "(?<![\\p{L}\\p{N}])(?:안녕하세요|안녕|하이|반가워|헬로|바이\\s*바이)(?![\\p{L}\\p{N}])"
        return text.precomposedStringWithCanonicalMapping.range(of: pattern, options: .regularExpression) != nil
    }

    /// Whole-phrase local command; words such as 손님 or 손이 아파 are not requests.
    static func isOfferhandRequest(_ text: String) -> Bool {
        var compact = text.precomposedStringWithCanonicalMapping.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        let commands = ["손내밀어주세요", "손내밀어줘", "손내밀어", "손해주세요", "손해봐", "손해줘", "손주세요", "손줘요", "손줘", "손"]
        guard !compact.isEmpty else { return false }
        while !compact.isEmpty {
            guard let command = commands.first(where: { compact.hasPrefix($0) }) else { return false }
            compact.removeFirst(command.count)
        }
        return true
    }

    static func isWinkRequest(_ text: String) -> Bool {
        winkRequestCount(text) > 0
    }

    /// Speech partials may accumulate several commands before a pause commits them.
    /// Match the entire phrase so narration and negation never become commands.
    static func winkRequestCount(_ text: String) -> Int {
        var remaining = text.precomposedStringWithCanonicalMapping.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        let commands = ["윙크해주세요", "윙크해줘요", "윙크해줘", "윙크해봐", "윙크해", "윙크"]
        var count = 0
        while !remaining.isEmpty {
            guard let command = commands.first(where: { remaining.hasPrefix($0) }) else { return 0 }
            remaining.removeFirst(command.count)
            count += 1
        }
        return count
    }

    /// Explicit character interaction: available even without a network connection.
    static func immediateEmotion(_ text: String) -> Emotion? {
        if isImmediateGreeting(text) { return .greeting }
        let compact = text.precomposedStringWithCanonicalMapping.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        return compact.contains("궁디팡팡") ? .happy : nil
    }

    static func canCommit(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !text.isEmpty else { return false }
        let lastWord = text.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? text
        let fragments = ["그런데", "하지만", "그래서", "아니", "정말", "같이", "나는", "너는", "너", "안", "못", "그리고", "근데", "그러다가", "지금은", "이제는"]
        let connectors = ["는데", "지만", "다고", "라고", "하려고", "하려면", "한다면", "했고", "하고", "해서"]
        return !fragments.contains(lastWord) && !connectors.contains { text.hasSuffix($0) }
    }

    /// Skip unresolved setup clauses, but retain already explicit feelings even
    /// when followed by a connector. The model still decides polarity/subject.
    static func canInterpretDuringSpeech(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard let last = trimmed.split(whereSeparator: \.isWhitespace).last else { return false }
        let word = String(last)
        let connectors = ["는데", "지만", "고", "서", "다가", "면서", "려고", "려면"]
        if connectors.contains(where: word.hasSuffix) {
            let feelings = ["행복", "기쁘", "기뻐", "기뻤", "좋아", "좋았", "속상", "서운", "슬프", "슬펐",
                            "걱정", "화나", "화났", "놀라", "놀랐", "궁금", "기대", "설레", "창피", "힘들",
                            "무서", "무섭", "불안", "즐거", "재밌", "안심"]
            return feelings.contains(where: word.contains)
        }
        return canCommit(trimmed)
    }

    static func canReactEarly(_ text: String) -> Bool {
        let compact = text.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation }
        return ["안녕", "안녕하세요", "하이", "반가워", "헬로", "hi", "hello", "고마워", "고마워요", "잘했어", "사랑해", "놀자"].contains(compact)
    }
}

/// Veto outdated reactions; this never chooses a new emotion from keywords.
/// Compatible new words may coexist with a grounded, still-current AI response.
nonisolated enum StoryResponseRelevance {
    static func allows(original: String, latest: String, emotion: Emotion) -> Bool {
        guard latest.hasPrefix(original) else { return false }
        let tail = String(latest.dropFirst(original.count)).filter { !$0.isWhitespace }
        guard !tail.isEmpty else { return true }
        // Corrections, contrast, quotation and negation require fresh interpretation.
        let revisions = ["아니", "않", "못", "없", "지만", "근데", "그런데", "그러다", "반면",
                         "사실", "지금은", "이제는", "결국", "라고", "안좋", "안행", "안기", "안괜"]
        if revisions.contains(where: tail.contains) { return false }
        let emotions: [(Emotion, [String])] = [
            (.happy, ["행복", "기뻐", "기뻤", "좋았", "좋아", "기분이좋", "괜찮아졌", "안심", "마음이놓", "마음이풀", "잘됐"]),
            (.expectation, ["기대", "설레"]),
            (.angry, ["화나", "화났", "화가", "짜증", "억울", "분하"]),
            (.disappointed, ["속상", "서운", "슬프", "슬펐", "걱정", "불안", "무서", "무섭", "힘들", "창피", "실망", "아쉽", "싫", "망했"]),
            (.surprised, ["깜짝", "놀라", "놀랐", "갑자기"]),
            (.questioned, ["궁금", "이해가안", "모르겠"])
        ]
        return !emotions.contains { candidate, words in
            candidate != emotion && words.contains(where: tail.contains)
        }
    }
}
