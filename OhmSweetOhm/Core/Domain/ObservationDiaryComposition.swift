import Foundation

/// Each story keeps its own accepted emotion. The model supplies only a short
/// heard-event clause; the app adds the pet's empathic reaction separately.
nonisolated enum ObservationDiaryComposition {
    struct Source {
        let text: String
        let emotion: Emotion
        let eventID: String?
    }

    struct Note {
        let sourceIndex: Int
        let interpretation: String
    }

    struct Output {
        let title: String
        let diary: String
        let usedSafeWording: Bool
        let cardDiary: String?

        init(title: String = "양파카의 관찰 일지", diary: String,
             usedSafeWording: Bool, cardDiary: String? = nil) {
            self.title = title
            self.diary = diary
            self.usedSafeWording = usedSafeWording
            self.cardDiary = cardDiary
        }
    }

    static func sources(in story: String, events: [SeedEvent] = [], fallbackEmotion: Emotion = .idle) -> [Source] {
        var sources: [Source] = []
        var usedEventIDs = Set<String>()
        var eventOrder: [String] = []
        var latestEvents: [String: SeedEvent] = [:]
        for event in events {
            if latestEvents[event.eventID] == nil { eventOrder.append(event.eventID) }
            latestEvents[event.eventID] = event
        }
        let distinctEvents = eventOrder.compactMap { latestEvents[$0] }
        // Keep utterance boundaries, including a correction in a later sentence.
        for part in story.components(separatedBy: .newlines) {
            let text = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let event = distinctEvents.first { event in
                guard event.source == .story, let utterance = event.utterance ?? event.evidence else { return false }
                return !usedEventIDs.contains(event.eventID) && normalized(utterance) == normalized(text)
            }
            if let event { usedEventIDs.insert(event.eventID) }
            sources.append(Source(text: text, emotion: event?.emotion ?? fallbackEmotion, eventID: event?.eventID))
        }
        return sources
    }

    /// Lossless character chunks for bounded model calls. The retained transcript
    /// is never replaced by these model inputs or by generated summaries.
    static func batches(_ sources: [Source], maximumCharacters: Int = 900, maximumSources: Int = 3) -> [[Source]] {
        precondition(maximumCharacters > 0 && maximumSources > 0)
        var batches: [[Source]] = []
        var batch: [Source] = []
        var size = 0
        for source in sources {
            var remaining = source.text[...]
            while !remaining.isEmpty {
                let count = min(remaining.count, maximumCharacters)
                let fragment = String(remaining.prefix(count))
                if !batch.isEmpty && (size + count > maximumCharacters || batch.count == maximumSources) {
                    batches.append(batch)
                    batch = []
                    size = 0
                }
                batch.append(Source(text: fragment, emotion: source.emotion, eventID: source.eventID))
                size += count
                remaining = remaining.dropFirst(count)
            }
        }
        if !batch.isEmpty { batches.append(batch) }
        return batches
    }

    static func compose(sources: [Source], notes: [Note], events: [SeedEvent] = [],
                        dizzyEvents: [ObservationDizzyEvent] = [], variation: Int = 0) -> Output {
        var paragraphs: [String] = []
        var usedSafeWording = false
        for (index, source) in sources.enumerated() {
            let reaction = reaction(to: source, variation: variation + index)
            let paragraph: String
            if let note = notes.first(where: { $0.sourceIndex == index }),
               isCoherentInterpretation(note.interpretation, source: source.text) {
                let clause = note.interpretation.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                paragraph = clause + (clause.hasSuffix("다니") ? "… " : ". ") + reaction
            } else {
                usedSafeWording = true
                // Don't fall back to direct quotation or display malformed text.
                paragraph = "들려준 마음을 조금 더 이해하고 싶었다."
            }
            if !paragraphs.contains(paragraph) { paragraphs.append(paragraph) }
        }
        paragraphs += ObservationInteractionNarration.paragraphs(events: events, dizzyEvents: dizzyEvents,
                                                                 variation: variation)
        return Output(diary: paragraphs.joined(separator: "\n\n"), usedSafeWording: usedSafeWording)
    }

    static func isCoherentInterpretation(_ value: String, source: String) -> Bool {
        guard !value.contains("?"), !value.contains("!"),
              !value.contains(where: { "\"'‘’“”".contains($0) }) else { return false }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let endings = ["다니", "구나", "모양이다", "나 보다", "가 보다", "것 같다", "것같다"]
        guard (8...120).contains(text.count), endings.contains(where: text.hasSuffix),
              !["어다니", "아다니", "요다니", "해다니"].contains(where: text.contains),
              !text.contains("\n"), !text.contains("?"), !text.contains("!"), !text.contains("."),
              !text.contains("사용자"), !text.contains("sourceIndex"),
              !text.contains("라고 했다"), !text.contains("말했다"),
              !text.contains(where: { "\"'‘’“”".contains($0) }) else { return false }
        let firstPerson = #"(?:^|\s)(?:나|나는|내가|내|우리)(?:\s|$)"#
        guard text.range(of: firstPerson, options: .regularExpression) == nil else { return false }
        let characters = Array(normalized(text))
        // Catch degenerate loops even when punctuation and spacing differ.
        if characters.count >= 16 {
            var fragments = Set<String>()
            for start in 0...(characters.count - 8) {
                let fragment = String(characters[start..<(start + 8)])
                if !fragments.insert(fragment).inserted { return false }
            }
        }
        let original = normalized(source)
        let reading = normalized(text)
        // Preserve unresolved expectations and explicit negation in the clause.
        if ["것같", "거같", "예정"].contains(where: original.contains),
           !["것같", "거같", "예정", "기대", "기로", "수있", "지도"].contains(where: reading.contains) { return false }
        if ["못", "않", "취소"].contains(where: original.contains),
           !["못", "않", "취소", "없", "어려"].contains(where: reading.contains) { return false }
        // Require some source vocabulary, rather than an unrelated event.
        let originalCharacters = Array(original)
        guard originalCharacters.count >= 2 else { return false }
        return (0..<(originalCharacters.count - 1)).contains { start in
            reading.contains(String(originalCharacters[start...(start + 1)]))
        }
    }

    private static func reaction(to source: Source, variation: Int) -> String {
        let options: [String]
        switch source.emotion {
        case .happy:
            options = ["나도 덩달아 기분이 좋아졌다.", "나도 괜히 즐거워졌다.", "나도 함께 기뻤다."]
        case .disappointed:
            options = ["아쉽", "아쉬"].contains(where: source.text.contains)
                ? ["나도 조금 아쉬웠다.", "나도 아쉬운 마음이 들었다.", "같이 아쉬워하게 됐다."]
                : ["나도 조금 속상했다.", "나도 마음이 조금 무거워졌다.", "가만히 곁에 있어 주고 싶었다."]
        case .expectation: options = ["나도 함께 기대하게 됐다.", "어떻게 될지 나도 궁금해졌다."]
        case .surprised: options = ["듣던 나도 깜짝 놀랐다."]
        case .angry: options = ["듣는 나도 화가 났다.", "나도 속상한 마음이 들었다."]
        case .questioned: options = ["나도 어떻게 된 일인지 궁금해졌다."]
        case .greeting: options = ["이야기를 들려주니 반가웠다."]
        case .idle, .closedUp, .closedDownFast, .closedDownSlow, .dizzy:
            options = ["들려준 이야기가 조금 더 궁금해졌다."]
        }
        return options[((variation % options.count) + options.count) % options.count]
    }

    private static func normalized(_ value: String) -> String {
        value.filter { !$0.isWhitespace && !$0.isPunctuation }
    }
}
