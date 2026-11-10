import Foundation

/// Session-level algorithm. No view state, persistence, model ownership or queue ownership.
/// Model responses are injected so failures at each stage can be tested deterministically.
@MainActor
final class DiaryGenerationPipeline {
    struct Result {
        let observation: ObservationDiaryComposition.Output
        let story: String
        let rawTranscript: String
        let memory: String
        let elapsed: TimeInterval
    }
    typealias Respond = @MainActor (String, String, Int) async throws -> String
    private let respond: Respond
    private let auditID: String?
    private let progress: (String) -> Void
    private let publish: (Result?) -> Void
    private(set) var result: Result? { didSet { publish(result) } }
    private(set) var errorMessage: String?
    private var stage = "이야기 요약"
    private var activityMessage = "" {
        didSet {
            progress(activityMessage)
            DiaryFlowAudit.record("generation_stage", session: auditID, fields: ["message": activityMessage])
        }
    }
    private enum WritingError: Error { case invalidSummary, invalidReaction }

    init(auditID: String? = nil, respond: @escaping Respond,
         progress: @escaping (String) -> Void = { _ in }, publish: @escaping (Result?) -> Void = { _ in }) {
        self.auditID = auditID
        self.respond = respond
        self.progress = progress
        self.publish = publish
    }
    private func text(instructions: String, input: String, tokens: Int) async throws -> String {
        try await respond(instructions, input, tokens)
    }

    func generate(story: String, rawTranscript: String, memory: String,
                  events: [SeedEvent], dizzyEvents: [ObservationDizzyEvent],
                  variation: Int, fallbackEmotion: Emotion) async {
        result = nil
        errorMessage = nil
        let began = ProcessInfo.processInfo.systemUptime
        func output(title: String, diary: String) -> Result {
            Result(observation: .init(title: title, diary: diary, usedSafeWording: false, cardDiary: diary),
                story: story, rawTranscript: rawTranscript, memory: memory,
                elapsed: ProcessInfo.processInfo.systemUptime - began)
        }
        do {
            stage = "이야기 요약"
            activityMessage = "들려준 이야기 전체를 정리하고 있어요…"
            var summary = ""
            let chunks = DiarySpeechPreparation.chunks(story, maximumCharacters: 700)
            if chunks.count <= 1 {
                // A short session needs no lossy rewrite: retain its whole meaning verbatim.
                summary = chunks.first ?? ""
            } else {
                for chunk in chunks {
                    try Task.checkCancellation()
                    let input = summary.isEmpty ? chunk : "앞부분 요약:\n" + summary + "\n이어서 들은 이야기:\n" + chunk
                    var acceptedSummary: String?
                    for attempt in 1...2 {
                        let candidate = try await text(instructions: Self.summaryInstructions,
                            input: "지구인이 들려준 이야기:\n" + input + "\n주요 사건과 기분의 변화, 마지막 결론을 연결해서 한두 문장으로 정리해줘. 잘못 들린 단어는 추측해서 바꾸지 않아도 돼.", tokens: 500)
                        traceProbe("summary_candidate", text: candidate)
                        let failures = DiarySessionText.basicFailures(candidate)
                        DiaryFlowAudit.record("summary_candidate_checked", session: auditID,
                            fields: ["attempt": String(attempt), "failures": failures.joined(separator: ",")])
                        if failures.isEmpty { acceptedSummary = candidate; break }
                    }
                    guard let acceptedSummary else { throw WritingError.invalidSummary }
                    summary = acceptedSummary
                }
            }
            traceProbe("summary", text: summary)
            DiaryFlowAudit.record("session_summary_completed", session: auditID,
                fields: ["chunks": String(chunks.count), "characters": String(summary.count),
                    "method": chunks.count <= 1 ? "lossless_short_session" : "model_summary"])

            let interactions = ObservationInteractionNarration.paragraphs(events: events,
                dizzyEvents: dizzyEvents, variation: variation)
            let source = "들려준 이야기:\n" + story + "\n확인된 상호작용:\n" + interactions.joined(separator: " ")
            // Ask for one curious thought without a role-playing script to imitate.
            // In this app the listening friend is Yangpaca; source events remain the human's.
            let input = DiaryReactionPrompt.make(story: summary, interactions: interactions)
            stage = "양파카의 생각 작성"
            activityMessage = "양파카가 이야기 전체에 대한 생각을 적고 있어요…"
            var accepted: String?
            var feedback = ""
            for attempt in 1...2 {
                try Task.checkCancellation()
                let response = try await text(instructions: DiaryReactionPrompt.instructions + feedback, input: input, tokens: 240)
                let candidate = DiarySessionText.removingSourceEcho(response, source: summary)
                traceProbe("candidate", text: candidate)
                var failures = DiarySessionText.basicFailures(candidate)
                if !DiarySessionText.hasObserverThought(candidate) { failures.append("missing_observer_thought") }
                if !DiarySessionText.isReaction(candidate, summary: summary) { failures.append("summary_copied") }
                DiaryFlowAudit.record("reaction_candidate_checked", session: auditID,
                    fields: ["attempt": String(attempt), "characters": String(candidate.count),
                        "failures": failures.joined(separator: ",")])
                if !failures.isEmpty {
                    feedback = "\n이야기를 듣고 떠오른 다른 생각도 들려줘."
                    continue
                }
                stage = "일지 내용 확인"
                let verdict = try await text(instructions: Self.reviewInstructions,
                    input: source + "\n양파카의 생각:\n" + candidate + "\n양파카의 생각에 원문에 없는 실제 사건이 추가되어 있나요? 호기심이나 질문은 실제 사건이 아닙니다. 추가된 실제 사건이 없으면 통과, 있으면 오류라고만 답해줘.", tokens: 100)
                traceProbe("review", text: verdict)
                let passed = DiarySessionText.reviewPassed(verdict)
                DiaryFlowAudit.record("reaction_review_checked", session: auditID,
                    fields: ["attempt": String(attempt), "passed": String(passed)])
                if passed { accepted = candidate; break }
                stage = "양파카의 생각 작성"
                feedback = "\n이야기를 듣고 떠오른 궁금한 점을 적어줘."
            }
            guard let diary = accepted else { throw WritingError.invalidReaction }
            // The actual generated body survives title errors. Never substitute fixed diary prose.
            result = output(title: "양파카의 관찰", diary: diary)
            DiaryFlowAudit.record("session_reaction_completed", session: auditID,
                fields: ["reactions": "1", "characters": String(diary.count), "sameCardAndDiary": "true"])

            stage = "제목 작성"
            activityMessage = "관찰 일지에 제목을 붙이고 있어요…"
            do {
                let title = try await text(instructions: Self.titleInstructions, input: diary + "\n이 글의 제목 하나만 2~12자로 지어줘.", tokens: 80)
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”‘’#")))
                traceProbe("title", text: title)
                if (2...12).contains(title.count), !title.contains(where: \.isNewline),
                   DiarySessionText.basicFailures(title).isEmpty {
                    result = output(title: title, diary: diary)
                } else {
                    DiaryFlowAudit.record("title_candidate_rejected", session: auditID,
                        fields: ["keptBody": "true", "characters": String(title.count)])
                }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { result = nil; return }
                DiaryFlowAudit.record("title_generation_failed", session: auditID,
                    fields: ["keptBody": "true", "errorCode": Self.auditErrorCode(error)])
            }
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { result = nil; return }
            errorMessage = stage + " 단계: " + Self.message(for: error)
            DiaryFlowAudit.record("generation_stage_failed", session: auditID,
                fields: ["message": stage, "reason": Self.message(for: error),
                    "errorCode": Self.auditErrorCode(error), "keptResult": "false"])
        }
    }

    /// Supplied debug fixtures only; real sessions never print their content.
    private func traceProbe(_ stage: String, text: String) {
        #if DEBUG
        if auditID?.hasPrefix("probe-") == true { print("[DiarySynthetic] \(stage) \(text)") }
        #endif
    }

    private static func auditErrorCode(_ error: Error) -> String {
        (error as? DiaryModelFailure)?.rawValue ?? "validation_or_other"
    }

    private static func message(for error: Error) -> String {
        if let error = error as? WritingError {
            switch error {
            case .invalidSummary: return "이야기의 흐름을 확인하지 못했어요. 원문을 보관했으니 다시 시도해 주세요."
            case .invalidReaction: return "이야기에 맞는 양파카의 생각을 완성하지 못했어요. 원문을 보관했으니 다시 시도해 주세요."
            }
        }
        switch error as? DiaryModelFailure {
        case .unsupportedLanguageOrLocale: return "기기 모델에서 한국어 생성 오류가 발생했어요. 다시 시도해 주세요."
        case .assetsUnavailable: return "기기의 모델이 준비되지 않았어요."
        case .guardrailViolation: return "기기의 입력·출력 검사에서 차단됐어요. 원문은 보관돼 있어요."
        case .refusal: return "기기 모델이 응답 생성을 거절했어요. 원문은 보관돼 있어요."
        case .exceededContextWindowSize: return "기기 모델이 이번 이야기를 한 번에 처리하지 못했어요. 원문은 보관돼 있어요."
        case .rateLimited, .concurrentRequests: return "기기 모델이 다른 작업을 하고 있어요. 잠시 후 다시 시도해 주세요."
        case .decodingFailure, .unsupportedGuide: return "기기 모델이 응답을 완성하지 못했어요. 다시 시도해 주세요."
        default: return "기기 모델의 응답을 받지 못했어요. 다시 시도해 주세요."
        }
    }

    private static let summaryInstructions = """
    한국어로 글의 전체 흐름을 정리해. 원문의 사건, 기분의 변화, 부정과 정정을 그대로 보존해.
    """
    private static let reviewInstructions = """
    한국어로 두 글의 사실관계를 비교해. 호기심이나 소망과 실제로 경험한 사건을 구분해.
    """
    private static let titleInstructions = """
    글의 내용을 대표하는 짧은 한국어 제목을 지어줘.
    """
}
