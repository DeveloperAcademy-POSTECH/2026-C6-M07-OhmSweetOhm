import Foundation

nonisolated struct ObservationUtterance: Codable {
    let id: UInt64
    var text: String
    var isFinal: Bool
}

nonisolated struct ObservationDizzyEvent: Codable {
    let id: UUID
    let occurredAt: Date
    let emotion: Emotion

    init(id: UUID = UUID(), occurredAt: Date = .now, emotion: Emotion = .dizzy) {
        self.id = id
        self.occurredAt = occurredAt
        self.emotion = emotion
    }
}

nonisolated struct AttachedObservationDraft: Identifiable, Codable {
    var id = UUID()
    let text: String
    let hasUnfinishedSpeech: Bool
    var utterances: [ObservationUtterance] = []
    var events: [SeedEvent] = []
    var dizzyEvents: [ObservationDizzyEvent] = []

    /// Keep every recognized utterance. Known interactions are narrated from
    /// their event metadata; unclassified and unfinished speech is also read.
    var storyText: String {
        guard !utterances.isEmpty else {
            return events.filter { $0.source == .story }.compactMap { $0.utterance ?? $0.evidence }.joined(separator: "\n")
        }
        return utterances.filter { turn in
            let event = events.last { $0.eventID.hasSuffix("/speech/\(turn.id)") }
                ?? events.last { !$0.eventID.contains("/speech/") && ($0.utterance ?? $0.evidence) == turn.text }
            return event == nil || event?.source == .story
        }.map(\.text).joined(separator: "\n")
    }

    var hasInteractions: Bool {
        events.contains { $0.source != .story } || !dizzyEvents.isEmpty
    }

    // Pick wording once per diary. Re-rendering/regeneration keeps that choice.
    var wordingVariation: Int { id.uuidString.utf8.reduce(0) { ($0 + Int($1)) % 3 } }
}

/// Current attached-mode visit only. Recognition revisions replace a turn rather
/// than appending partial hypotheses or depending on emotion/reward acceptance.
nonisolated struct AttachedObservationTranscript {
    private var turns: [ObservationUtterance] = []
    private var events: [SeedEvent] = []
    private var dizzyEvents: [ObservationDizzyEvent] = []

    mutating func recordEvent(_ event: SeedEvent) {
        var event = event
        if event.source == .story, let id = speechID(for: event),
           let turn = turns.last(where: { $0.id == id }) {
            event.utterance = turn.text
        }
        if let index = events.firstIndex(where: { $0.eventID == event.eventID }) {
            // Classification/emotion revisions replace the event, not its count.
            events[index] = event
        } else {
            events.append(event)
        }
    }

    mutating func recordDizzy(_ event: ObservationDizzyEvent) {
        if let index = dizzyEvents.firstIndex(where: { $0.id == event.id }) {
            dizzyEvents[index] = event
        } else {
            dizzyEvents.append(event)
        }
    }

    mutating func record(_ text: String, isFinal: Bool, utteranceID: UInt64) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return }
        if let index = turns.firstIndex(where: { $0.id == utteranceID }) {
            guard !turns[index].isFinal || isFinal else { return }
            turns[index].text = text
            turns[index].isFinal = isFinal
        } else {
            turns.append(ObservationUtterance(id: utteranceID, text: text, isFinal: isFinal))
        }
        // An early accepted mood may precede the completed recognition. Keep
        // that mood as a hint, but review the latest text of the same utterance.
        // A delayed partial rejected above must not overwrite the final text.
        for index in events.indices where events[index].source == .story && speechID(for: events[index]) == utteranceID {
            events[index].utterance = text
        }
    }

    private func speechID(for event: SeedEvent) -> UInt64? {
        // Existing production IDs: <session UUID>/speech/<utterance ID>.
        let components = event.eventID.split(separator: "/")
        guard components.count == 3, components[1] == "speech" else { return nil }
        return UInt64(components[2])
    }

    func draft() -> AttachedObservationDraft {
        let text = turns.map(\.text).joined(separator: "\n")
        return AttachedObservationDraft(text: text,
                                        hasUnfinishedSpeech: turns.contains { !$0.isFinal },
                                        utterances: turns,
                                        events: events, dizzyEvents: dizzyEvents)
    }
}
