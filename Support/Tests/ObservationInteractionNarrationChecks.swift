import Foundation

@main struct ObservationInteractionNarrationChecks {
    static func event(_ id: String, _ source: SeedSource, _ emotion: Emotion, _ text: String? = nil) -> SeedEvent {
        SeedEvent(eventID: id, evidence: text, emotion: emotion, occurredAt: .now,
                  source: source, utterance: text)
    }

    static func main() {
        var session = AttachedObservationTranscript()
        session.record("양파카", isFinal: true, utteranceID: 1)
        session.record("윙크", isFinal: true, utteranceID: 2)
        let coffee = "나 오늘 커피 마셨는데 기분이 좋았어"
        session.record(coffee, isFinal: true, utteranceID: 3)
        session.recordEvent(event("story", .story, .happy, coffee))
        session.recordEvent(event("name-1", .nameCall, .happy, "양파카"))
        session.recordEvent(event("wink", .wink, .happy, "윙크"))
        session.recordEvent(event("name-2", .nameCall, .happy, "초코야"))
        session.recordEvent(event("name-3", .nameCall, .happy, "초코"))
        // Same onSeed delivery does not turn three calls into four.
        session.recordEvent(event("name-3", .nameCall, .happy, "초코"))
        for id in 1...3 { session.recordEvent(event("fist-\(id)", .fist, .angry)) }
        let shake = ObservationDizzyEvent()
        session.recordDizzy(shake)
        session.recordDizzy(shake)
        session.recordDizzy(ObservationDizzyEvent())
        session.recordDizzy(ObservationDizzyEvent())

        let draft = session.draft()
        precondition(draft.storyText == coffee, "Interaction commands must never be passed as stories")
        precondition(draft.text.contains("윙크"), "Raw speech remains inspectable")
        precondition(draft.dizzyEvents.count == 3)
        let summaries = ObservationInteractionNarration.summaries(events: draft.events)
        precondition(summaries.first(where: { $0.source == .nameCall })?.count == 3)
        precondition(!summaries.contains(where: { $0.source == .story }))
        let output = ObservationDiaryComposition.compose(sources: ObservationDiaryComposition.sources(in: draft.storyText, events: draft.events), notes: [],
                                                         events: draft.events, dizzyEvents: draft.dizzyEvents)
        precondition(output.diary.contains("오늘 내 이름을 많이 불러줘서 행복했다."))
        precondition(output.diary.contains("나 오늘 윙크했다!"))
        precondition(output.diary.contains("자꾸 나를 때려서 기분이 나빴다"))
        precondition(output.diary.contains("오늘 너무 어지러웠다"))
        precondition(!output.diary.contains("‘윙크’라고 했다"))

        // Existing event updates replace source/emotion, without incrementing
        // counts or keeping an old positive feeling after a negative revision.
        var revised = AttachedObservationTranscript()
        revised.recordEvent(event("one", .nameCall, .happy))
        revised.recordEvent(event("one", .nameCall, .disappointed))
        let revisedDraft = revised.draft()
        let negative = ObservationInteractionNarration.paragraphs(events: revisedDraft.events,
                                                                  dizzyEvents: [], variation: 0).joined()
        precondition(revisedDraft.events.count == 1)
        precondition(negative.contains("속상했다"))
        precondition(!negative.contains("행복") && !negative.contains("많이"))

        // Angry story empathy must not be narrated as being hit.
        let storyOnly = ObservationInteractionNarration.paragraphs(
            events: [event("angry-story", .story, .angry, "나는 오늘 화났어")],
            dizzyEvents: [], variation: 0)
        precondition(storyOnly.isEmpty)
        let singleFist = ObservationInteractionNarration.paragraphs(
            events: [event("one-fist", .fist, .angry)], dizzyEvents: [], variation: 0).joined()
        precondition(!singleFist.contains("자꾸") && !singleFist.contains("여러 번"))

        // Positive alternatives vary across diaries, remain deterministic within
        // a diary, and never reverse the recorded emotion.
        var alternatives = Set<String>()
        for variation in 0...2 {
            let lines = ObservationInteractionNarration.paragraphs(events: draft.events,
                                                                   dizzyEvents: [], variation: variation)
            precondition(lines == ObservationInteractionNarration.paragraphs(events: draft.events,
                                                                             dizzyEvents: [], variation: variation))
            alternatives.insert(lines[0])
        }
        precondition(alternatives.count == 3)
        let fresh = AttachedObservationTranscript().draft()
        precondition(fresh.events.isEmpty && fresh.dizzyEvents.isEmpty && !fresh.hasInteractions)
        print("Observation interaction narration checks passed")
        print(output.diary)
    }
}
