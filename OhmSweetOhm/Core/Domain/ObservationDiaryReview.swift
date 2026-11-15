import Foundation

/// Final-review policy, shared by the model adapter and offline regression checks.
/// Model approval alone is insufficient: every source needs a grounded finding.
nonisolated enum ObservationDiaryReview {
    enum Stage { case writing, reviewing, rewriting, rechecking }

    struct Finding {
        let sourceIndex: Int
        let emotion: Emotion?
        let evidence: String
    }

    struct Report {
        let factsMatch: Bool
        let naturalKorean: Bool
        let emotionsMatch: Bool
        let findings: [Finding]
    }

    struct Decision {
        let approved: Bool
        let revisedSources: [ObservationDiaryComposition.Source]?
    }

    @MainActor
    static func produceAll(sources: [ObservationDiaryComposition.Source], events: [SeedEvent],
                           dizzyEvents: [ObservationDizzyEvent], variation: Int,
                           stage: (Stage, Int, Int) -> Void = { _, _, _ in },
                           generate: ([ObservationDiaryComposition.Source], Int, String) async throws -> [ObservationDiaryComposition.Note],
                           review: ([ObservationDiaryComposition.Source], [ObservationDiaryComposition.Note], ObservationDiaryComposition.Output, String) async throws -> Report
    ) async throws -> ObservationDiaryComposition.Output {
        let batches = ObservationDiaryComposition.batches(sources)
        var sections: [String] = []
        var previousTranscript = ""
        var withheldSection = false
        for (index, batch) in batches.enumerated() {
            try Task.checkCancellation()
            let context = previousTranscript
            let output = try await produce(sources: batch, events: [], dizzyEvents: [], variation: variation + index,
                stage: { stage($0, index + 1, batches.count) },
                generate: { sources, attempt in try await generate(sources, attempt, context) },
                review: { sources, notes, candidate in try await review(sources, notes, candidate, context) })
            if !output.diary.isEmpty { sections.append(output.diary) }
            withheldSection = withheldSection || output.usedSafeWording
            // Context is derived from recognized speech, never generated prose.
            previousTranscript = String((previousTranscript + "\n" + batch.map(\.text).joined(separator: "\n")).suffix(600))
        }
        sections += ObservationInteractionNarration.paragraphs(events: events, dizzyEvents: dizzyEvents, variation: variation)
        return .init(diary: sections.joined(separator: "\n\n"), usedSafeWording: withheldSection)
    }

    @MainActor
    static func produce(sources: [ObservationDiaryComposition.Source], events: [SeedEvent],
                        dizzyEvents: [ObservationDizzyEvent], variation: Int,
                        stage: (Stage) -> Void = { _ in },
                        generate: ([ObservationDiaryComposition.Source], Int) async throws -> [ObservationDiaryComposition.Note],
                        review: ([ObservationDiaryComposition.Source], [ObservationDiaryComposition.Note], ObservationDiaryComposition.Output) async throws -> Report
    ) async throws -> ObservationDiaryComposition.Output {
        guard !sources.isEmpty else {
            return ObservationDiaryComposition.compose(sources: [], notes: [], events: events,
                                                        dizzyEvents: dizzyEvents, variation: variation)
        }
        var workingSources = sources
        for attempt in 0..<2 {
            try Task.checkCancellation()
            stage(attempt == 0 ? .writing : .rewriting)
            let notes = try await generate(workingSources, attempt)
            try Task.checkCancellation()
            let candidate = ObservationDiaryComposition.compose(sources: workingSources, notes: notes, events: events,
                                                                 dizzyEvents: dizzyEvents, variation: variation)
            stage(attempt == 0 ? .reviewing : .rechecking)
            let report = try await review(workingSources, notes, candidate)
            try Task.checkCancellation()
            let decision = assess(sources: workingSources, candidate: candidate, report: report)
            if decision.approved { return candidate }
            if let revised = decision.revisedSources { workingSources = revised }
        }
        return withheld(events: events, dizzyEvents: dizzyEvents, variation: variation)
    }

    static func assess(sources: [ObservationDiaryComposition.Source],
                       candidate: ObservationDiaryComposition.Output, report: Report) -> Decision {
        guard report.findings.count == sources.count,
              Set(report.findings.map(\.sourceIndex)) == Set(sources.indices) else {
            return Decision(approved: false, revisedSources: nil)
        }
        var revised: [ObservationDiaryComposition.Source] = []
        for (index, source) in sources.enumerated() {
            guard let finding = report.findings.first(where: { $0.sourceIndex == index }),
                  let emotion = finding.emotion else {
                return Decision(approved: false, revisedSources: nil)
            }
            let evidence = finding.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !evidence.isEmpty, evidence.count <= 100, source.text.contains(evidence),
                  supportsPositiveEmotion(emotion, evidence: evidence) else {
                return Decision(approved: false, revisedSources: nil)
            }
            revised.append(.init(text: source.text, emotion: emotion, eventID: source.eventID))
        }
        let moodsUnchanged = zip(sources, revised).allSatisfy { $0.emotion == $1.emotion }
        return Decision(approved: report.factsMatch && report.naturalKorean && report.emotionsMatch
                        && moodsUnchanged && !candidate.usedSafeWording,
                        revisedSources: revised)
    }

    static func withheld(events: [SeedEvent], dizzyEvents: [ObservationDizzyEvent], variation: Int) -> ObservationDiaryComposition.Output {
        let interactions = ObservationInteractionNarration.paragraphs(events: events, dizzyEvents: dizzyEvents, variation: variation)
        return .init(diary: interactions.joined(separator: "\n\n"), usedSafeWording: true)
    }

    private static func supportsPositiveEmotion(_ emotion: Emotion, evidence: String) -> Bool {
        // A veto on ungrounded positive approval, not a keyword mood classifier.
        // In particular, '한탄하고 싶어' cannot justify happy/expectation.
        let text = evidence.filter { !$0.isWhitespace && !$0.isPunctuation }
        if emotion == .happy {
            let negated = ["안좋", "좋지않", "좋아하지않", "행복하지않", "기쁘지않", "즐겁지않", "재밌지않", "아니", "적없"]
            guard !negated.contains(where: text.contains) else { return false }
            return ["좋았", "좋아", "좋다", "행복", "기뻐", "기쁘", "기뻤", "즐거", "즐겁", "재밌", "맛있", "만족", "안심", "다행"]
                .contains(where: text.contains)
        }
        if emotion == .expectation {
            guard !["기대하지않", "기대안", "설레지않"].contains(where: text.contains) else { return false }
            return ["기대", "설레", "설렘", "두근"].contains(where: text.contains)
        }
        return true
    }
}
