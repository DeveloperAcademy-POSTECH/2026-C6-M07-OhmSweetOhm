import Foundation

@main struct ObservationDiaryReviewChecks {
    @MainActor static func main() async throws {
        let text = "그냥 한탄 좀 해야겠다. 팀이 자꾸 빨리 가고 싶어 자꾸 열받게 해서 짜증나 죽겠어"
        let sources = [ObservationDiaryComposition.Source(text: text, emotion: .happy, eventID: "bad-live-mood")]
        let broken = [ObservationDiaryComposition.Note(sourceIndex: 0, interpretation: "한탄하고 싶어다니")]
        precondition(!ObservationDiaryComposition.isCoherentInterpretation(broken[0].interpretation, source: text))
        let angry = ObservationDiaryReview.Finding(sourceIndex: 0, emotion: .angry, evidence: "짜증나 죽겠어")
        var generatedMoods: [Emotion] = []
        var stages: [ObservationDiaryReview.Stage] = []
        var reviews = 0
        let fixed = try await ObservationDiaryReview.produce(
            sources: sources, events: [], dizzyEvents: [], variation: 0, stage: { stages.append($0) },
            generate: { working, attempt in
                generatedMoods.append(working[0].emotion)
                return attempt == 0 ? broken : [.init(sourceIndex: 0, interpretation: "팀이 자꾸 열받게 해서 짜증이 났다니")]
            }, review: { _, _, candidate in
                reviews += 1
                if reviews == 1 {
                    return .init(factsMatch: false, naturalKorean: false, emotionsMatch: false, findings: [angry])
                }
                precondition(candidate.diary.contains("팀이 자꾸 열받게 해서"))
                precondition(!candidate.diary.contains("기분이 좋아") && !candidate.diary.contains("즐거워"))
                return .init(factsMatch: true, naturalKorean: true, emotionsMatch: true, findings: [angry])
            })
        precondition(generatedMoods == [.happy, .angry] && reviews == 2)
        precondition(stages == [.writing, .reviewing, .rewriting, .rechecking])
        precondition(!fixed.usedSafeWording && fixed.diary.contains("듣는 나도 화가 났다"))

        // A changed mood requires rewrite + a second review even if the first
        // reviewer mistakenly marks all booleans true.
        let moodChange = ObservationDiaryReview.assess(sources: sources, candidate: fixed,
            report: .init(factsMatch: true, naturalKorean: true, emotionsMatch: true, findings: [angry]))
        precondition(!moodChange.approved && moodChange.revisedSources?[0].emotion == .angry)

        // Valid positive stories are still allowed with direct positive evidence.
        let coffee = ObservationDiaryComposition.Source(text: "커피가 맛있어서 기분이 좋았어", emotion: .happy, eventID: "coffee")
        let positive = ObservationDiaryComposition.compose(sources: [coffee], notes: [
            .init(sourceIndex: 0, interpretation: "커피가 맛있어서 기분이 좋았다니")
        ])
        let approved = ObservationDiaryReview.assess(sources: [coffee], candidate: positive,
            report: .init(factsMatch: true, naturalKorean: true, emotionsMatch: true,
                          findings: [.init(sourceIndex: 0, emotion: .happy, evidence: "기분이 좋았어")]))
        precondition(approved.approved && !positive.usedSafeWording)

        // An approving model cannot use '하고 싶어' as positive evidence. After
        // two failed reviews the old happy template must not leak into fallback.
        var attempts = 0
        let withheld = try await ObservationDiaryReview.produce(
            sources: sources, events: [], dizzyEvents: [], variation: 0,
            generate: { _, _ in
                attempts += 1
                return [.init(sourceIndex: 0, interpretation: "한탄을 하고 싶은 모양이다")]
            }, review: { _, _, _ in
                .init(factsMatch: true, naturalKorean: true, emotionsMatch: true,
                      findings: [.init(sourceIndex: 0, emotion: .happy, evidence: "빨리 가고 싶어")])
            })
        precondition(attempts == 2 && withheld.usedSafeWording)
        precondition(!withheld.diary.contains("좋아") && !withheld.diary.contains("즐거워"))

        let candidate = ObservationDiaryComposition.compose(sources: sources, notes: [
            .init(sourceIndex: 0, interpretation: "한탄을 하고 싶은 모양이다")
        ])
        for findings in [
            [ObservationDiaryReview.Finding(sourceIndex: 0, emotion: .angry, evidence: "원문에 없는 분노")],
            [.init(sourceIndex: 0, emotion: nil, evidence: "짜증나 죽겠어")],
            [.init(sourceIndex: 0, emotion: .angry, evidence: "짜증나 죽겠어"), angry]
        ] {
            let decision = ObservationDiaryReview.assess(sources: sources, candidate: candidate,
                report: .init(factsMatch: true, naturalKorean: true, emotionsMatch: true, findings: findings))
            precondition(!decision.approved && decision.revisedSources == nil)
        }

        // Review failure throws without returning the unreviewed candidate.
        enum Unavailable: Error { case review }
        do {
            _ = try await ObservationDiaryReview.produce(sources: sources, events: [], dizzyEvents: [], variation: 0,
                generate: { _, _ in [] }, review: { _, _, _ in throw Unavailable.review })
            preconditionFailure("Unreviewed output must not be returned")
        } catch Unavailable.review { }

        // Closing the screen during the final review must not publish a diary.
        var reviewing = false
        let task = Task { @MainActor in
            try await ObservationDiaryReview.produce(sources: sources, events: [], dizzyEvents: [], variation: 0,
                generate: { _, _ in [] }, review: { _, _, _ in
                    reviewing = true
                    try await Task.sleep(for: .seconds(5))
                    return .init(factsMatch: true, naturalKorean: true, emotionsMatch: true, findings: [angry])
                })
        }
        while !reviewing { await Task.yield() }
        task.cancel()
        do {
            _ = try await task.value
            preconditionFailure("Cancelled review must not publish")
        } catch is CancellationError { }

        // Recorded interaction-only visits still need no language model.
        let wink = SeedEvent(eventID: "wink", evidence: "윙크", emotion: .happy, occurredAt: .now, source: .wink)
        let interaction = try await ObservationDiaryReview.produce(sources: [], events: [wink], dizzyEvents: [], variation: 0,
            generate: { _, _ in preconditionFailure("No model needed") },
            review: { _, _, _ in preconditionFailure("No model needed") })
        precondition(interaction.diary.contains("윙크했다"))

        // All turns, not just the final three, must reach writing and review.
        let allSources = (1...8).map { ObservationDiaryComposition.Source(text: "오늘 \($0)번째 이야기를 들려줬어", emotion: .idle, eventID: "turn-\($0)") }
        var seen: [String] = []
        var reviewed: [String] = []
        let whole = try await ObservationDiaryReview.produceAll(sources: allSources, events: [], dizzyEvents: [], variation: 0,
            generate: { sources, _, context in
                if !seen.isEmpty { precondition(!context.isEmpty) }
                seen += sources.map(\.text)
                return sources.enumerated().map { .init(sourceIndex: $0.offset, interpretation: "오늘 \(seen.count - sources.count + $0.offset + 1)번째 이야기를 들려줬구나") }
            }, review: { sources, _, _, _ in
                reviewed += sources.map(\.text)
                return .init(factsMatch: true, naturalKorean: true, emotionsMatch: true,
                             findings: sources.enumerated().map { .init(sourceIndex: $0.offset, emotion: .idle, evidence: $0.element.text) })
            })
        precondition(seen == allSources.map(\.text) && reviewed == seen)
        precondition(!whole.usedSafeWording && whole.diary.contains("1번째") && whole.diary.contains("8번째"))
        let longText = String(repeating: "앞뒤 내용이 모두 남아야 한다. ", count: 180)
        let fragments = ObservationDiaryComposition.batches([.init(text: longText, emotion: .idle, eventID: "long")])
        precondition(fragments.flatMap { $0 }.map(\.text).joined() == longText)
        precondition(fragments.allSatisfy { $0.count <= 3 && $0.map(\.text).joined().count <= 900 })
        print("Observation diary review checks passed")
        print(fixed.diary)
    }
}
