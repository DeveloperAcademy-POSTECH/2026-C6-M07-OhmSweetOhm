import Combine
import Foundation

/// View-facing state only. The service owns persistence and retries;
/// the pipeline owns stages; the adapter owns Foundation Models calls.
@MainActor
final class ObservationDiaryGenerator: ObservableObject {
    typealias Result = DiaryGenerationPipeline.Result
    @Published private(set) var isAvailable = false
    @Published private(set) var availabilityMessage = "모델 준비 상태 확인 중"
    @Published private(set) var isGenerating = false
    @Published private(set) var activityMessage = "양파카가 일지를 쓰고 있어요…"
    @Published private(set) var result: Result?
    @Published private(set) var errorMessage: String?
    private let auditID: String?
    private let model = OnDeviceDiaryModel()

    init(auditID: String? = nil) { self.auditID = auditID }

    func refreshAvailability() {
        model.refreshAvailability()
        isAvailable = model.isAvailable
        availabilityMessage = model.availabilityMessage
    }

    func generate(story: String, rawTranscript: String, memory: String,
                  events: [SeedEvent], dizzyEvents: [ObservationDizzyEvent],
                  variation: Int, fallbackEmotion: Emotion) async {
        guard !isGenerating else { return }
        isGenerating = true
        result = nil
        errorMessage = nil
        activityMessage = "앞선 일지 작업을 기다리고 있어요…"
        guard await DiaryGenerationGate.shared.acquire() else { isGenerating = false; return }
        defer { DiaryGenerationGate.shared.release(); isGenerating = false }
        refreshAvailability()
        guard isAvailable else { errorMessage = availabilityMessage; return }
        let pipeline = DiaryGenerationPipeline(auditID: auditID, respond: { [model] instructions, input, tokens in
            try await model.respond(instructions: instructions, input: input, tokens: tokens)
        }, review: { [model] instructions, input in
            try await model.review(instructions: instructions, input: input)
        }, progress: { [weak self] in self?.activityMessage = $0 }, publish: { [weak self] in self?.result = $0 })
        await pipeline.generate(story: story, rawTranscript: rawTranscript, memory: memory,
            events: events, dizzyEvents: dizzyEvents, variation: variation, fallbackEmotion: fallbackEmotion)
        result = pipeline.result
        errorMessage = pipeline.errorMessage
    }
}
