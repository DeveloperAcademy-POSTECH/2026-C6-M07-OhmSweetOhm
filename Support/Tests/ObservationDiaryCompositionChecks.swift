import Foundation

@main struct ObservationDiaryCompositionChecks {
    static func event(_ id: String, _ text: String, _ emotion: Emotion, source: SeedSource = .story) -> SeedEvent {
        SeedEvent(eventID: id, evidence: text, emotion: emotion, occurredAt: .now,
                  source: source, utterance: text)
    }

    static func main() {
        let walk = "오늘 친구랑 산책하기로 했는데 비가 와서 못 갔어 조금 아쉬웠어"
        let coffee = "나 오늘 커피 마셨는데 맛있어서 기분이 좋았어"
        let samsung = "삼성이 이길 것 같아서 기대돼"
        let events = [event("walk", walk, .disappointed), event("coffee", coffee, .happy),
                      event("samsung", samsung, .expectation)]
        let sources = ObservationDiaryComposition.sources(in: [walk, coffee, samsung].joined(separator: "\n"), events: events)
        precondition(sources.map(\.emotion) == [.disappointed, .happy, .expectation])
        precondition(sources.map(\.eventID) == ["walk", "coffee", "samsung"])
        let output = ObservationDiaryComposition.compose(sources: sources, notes: [
            .init(sourceIndex: 0, interpretation: "친구와 산책하기로 했는데 비가 와서 못 갔다니"),
            .init(sourceIndex: 1, interpretation: "커피가 맛있어서 기분이 좋았다니"),
            .init(sourceIndex: 2, interpretation: "삼성이 이길 것 같아서 기대된다니")
        ], events: events)
        precondition(output.diary.contains("못 갔다니… 나도 조금 아쉬웠다."))
        precondition(output.diary.contains("커피가 맛있어서 기분이 좋았다니… 나도 괜히 즐거워졌다."))
        precondition(output.diary.contains("삼성이 이길 것 같아서 기대된다니… 나도 함께 기대하게 됐다."))
        precondition(!output.diary.contains("라고 했다") && !output.diary.contains("‘"))
        precondition(!output.usedSafeWording)

        // Repetition, first-person experience, and lost negation/uncertainty
        // must not be displayed as an observation of the user's experience.
        for broken in [
            "오늘 기분이 좋다 기분이 좋다 기분이 좋다 기분이 좋다니",
            "내가 커피를 마셔서 기분이 좋았다니",
            "나는 오늘 친구와 산책을 못 갔다니",
            "커피가 맛있었다고 말했다니",
            "커피가 맛있어서 기분이 좋았다니?"
        ] {
            precondition(!ObservationDiaryComposition.isCoherentInterpretation(broken, source: coffee))
        }
        precondition(!ObservationDiaryComposition.isCoherentInterpretation("친구와 즐겁게 산책을 다녀왔다니", source: walk))
        precondition(!ObservationDiaryComposition.isCoherentInterpretation("삼성이 드디어 이겼다니", source: samsung))
        let safe = ObservationDiaryComposition.compose(sources: sources, notes: [
            .init(sourceIndex: 0, interpretation: "친구와 즐겁게 산책을 다녀왔다니"),
            .init(sourceIndex: 1, interpretation: "내가 커피를 마셨다니"),
            .init(sourceIndex: 2, interpretation: "삼성이 드디어 이겼다니")
        ])
        precondition(safe.usedSafeWording)
        precondition(!safe.diary.contains("이겼다니") && !safe.diary.contains("다녀왔다니"))
        precondition(!safe.diary.contains("라고 했다") && !safe.diary.contains("내가 커피"))
        precondition(safe.diary.contains("들려준 마음을 조금 더 이해하고 싶었다"))

        // Edited text uses the selected test mood, not an unrelated old event.
        let edited = ObservationDiaryComposition.sources(in: "커피가 별로였어", events: events, fallbackEmotion: .disappointed)
        precondition(edited[0].emotion == .disappointed && edited[0].eventID == nil)
        let interaction = event("hand", coffee, .happy, source: .offerHand)
        let unmatched = ObservationDiaryComposition.sources(in: coffee, events: [interaction])
        precondition(unmatched[0].emotion == .idle && unmatched[0].eventID == nil)
        let updated = ObservationDiaryComposition.sources(in: coffee, events: [events[1], event("coffee", coffee, .disappointed)])
        precondition(updated[0].emotion == .disappointed)

        // Don't split a correction away from the final emotion of its utterance.
        let correction = "기분 좋았어. 하지만 지금은 속상해."
        let corrected = ObservationDiaryComposition.sources(in: correction, events: [event("corrected", correction, .disappointed)])
        precondition(corrected.count == 1 && corrected[0].emotion == .disappointed)
        let upset = ObservationDiaryComposition.compose(sources: corrected, notes: [
            .init(sourceIndex: 0, interpretation: "기분이 좋았지만 지금은 속상한 모양이다")
        ])
        precondition(!upset.diary.contains("즐거워") && upset.diary.contains("속상"))
        let repeated = ObservationDiaryComposition.sources(in: coffee + "\n" + coffee + "\n" + samsung)
        precondition(repeated.count == 3, "Repeated but separate utterances must not be dropped")
        print("Observation diary composition checks passed")
        print(output.diary)
    }
}
