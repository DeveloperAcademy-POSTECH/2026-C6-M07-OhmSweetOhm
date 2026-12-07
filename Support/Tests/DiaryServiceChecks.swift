import Combine
import Foundation

/// Controlled model boundary; the real service and persistent store are tested.
@MainActor final class ObservationDiaryGenerator {
    struct Result { let observation: ObservationDiaryComposition.Output }
    static var requests: [ObservationDiaryGenerator] = []
    @Published var activityMessage = "모델 대기 중"
    var result: Result?
    var errorMessage: String?
    private var continuation: CheckedContinuation<Void, Never>?
    init(auditID: String?) {}
    func generate(story: String, rawTranscript: String, memory: String, events: [SeedEvent],
                  dizzyEvents: [ObservationDizzyEvent], variation: Int, fallbackEmotion: Emotion) async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            Self.requests.append(self)
        }
    }
    func finish(body: String? = nil, error: String? = nil) {
        result = body.map { Result(observation: .init(title: "관찰", diary: $0, usedSafeWording: false, cardDiary: $0)) }
        errorMessage = error
        continuation?.resume()
        continuation = nil
    }
}

@main struct DiaryServiceChecks {
    @MainActor static func wait(_ condition: () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        preconditionFailure("Asynchronous service transition timed out")
    }
    @MainActor static func main() async {
        let suite = "oso-service-checks-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        let service = ObservationDiaryService()
        let draft = AttachedObservationDraft(text: "오늘 이야기를 들려줬어.", hasUnfinishedSpeech: false)
        precondition(store.recordSession(draft))
        service.generate(draft, store: store)
        await wait { ObservationDiaryGenerator.requests.count == 1 }
        service.generate(draft, store: store)
        precondition(ObservationDiaryGenerator.requests.count == 1)
        ObservationDiaryGenerator.requests[0].activityMessage = "일지 내용 확인 중"
        precondition(service.generationStages[draft.id] == "일지 내용 확인 중")
        ObservationDiaryGenerator.requests[0].finish()
        await wait { service.activeSessionIDs.isEmpty }
        precondition(service.generationErrors[draft.id]?.contains("중단") == true)
        precondition(!store.hasSavedDiary(sessionID: draft.id))
        precondition(store.memories[0].rawTranscript == draft.text)

        service.generate(draft, store: store)
        await wait { ObservationDiaryGenerator.requests.count == 2 }
        precondition(service.generationErrors[draft.id] == nil && store.memories[0].diaryError == nil)
        ObservationDiaryGenerator.requests[1].finish(body: "들은 이야기가 마음에 남는다.")
        await wait { service.activeSessionIDs.isEmpty }
        precondition(store.hasSavedDiary(sessionID: draft.id))
        service.generate(draft, store: store, replacingExisting: true)
        await wait { ObservationDiaryGenerator.requests.count == 3 }
        ObservationDiaryGenerator.requests[2].finish(error: "기기의 입력·출력 검사에서 차단됐어요.")
        await wait { service.activeSessionIDs.isEmpty }
        precondition(store.memories[0].observationDiary == "들은 이야기가 마음에 남는다.")
        precondition(service.generationErrors[draft.id]?.contains("차단") == true)

        let another = AttachedObservationDraft(text: "다음 이야기야.", hasUnfinishedSpeech: false)
        precondition(store.recordSession(another))
        service.generate(another, store: store)
        await wait { ObservationDiaryGenerator.requests.count == 4 }
        service.cancelAll()
        service.generate(another, store: store)
        await wait { ObservationDiaryGenerator.requests.count == 5 }
        ObservationDiaryGenerator.requests[3].finish(body: "취소된 예전 결과")
        for _ in 0..<10 { await Task.yield() }
        precondition(service.activeSessionIDs.contains(another.id), "Old cleanup must not erase a new retry")
        precondition(!store.hasSavedDiary(sessionID: another.id))
        ObservationDiaryGenerator.requests[4].finish(body: "최신 결과")
        await wait { service.activeSessionIDs.isEmpty }
        precondition(store.memories.first { $0.id == another.id.uuidString }?.observationDiary == "최신 결과")
        print("PASS: retry lifecycle, live stages, explicit nil-result failure, successful persistence, saved-body preservation and stale cancellation")
    }
}
