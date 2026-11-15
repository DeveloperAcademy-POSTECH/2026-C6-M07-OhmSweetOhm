import Combine
import Foundation

/// Owns generation tasks beyond the lifetime of a sheet or home screen.
@MainActor
final class ObservationDiaryService: ObservableObject {
    @Published private(set) var activeSessionIDs: Set<UUID> = []
    @Published private(set) var generationErrors: [UUID: String] = [:]
    @Published private(set) var generationStages: [UUID: String] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var attempts: [UUID: UUID] = [:]

    func generate(_ draft: AttachedObservationDraft, store: MemoryStore, replacingExisting: Bool = false) {
        guard tasks[draft.id] == nil, (replacingExisting || !store.hasSavedDiary(sessionID: draft.id)),
              !draft.text.isEmpty || draft.hasInteractions else { return }
        let story = store.editedStoryText(sessionID: draft.id) ?? draft.storyText
        let attempt = UUID()
        attempts[draft.id] = attempt
        activeSessionIDs.insert(draft.id)
        generationErrors[draft.id] = nil
        store.setDiaryError(sessionID: draft.id, message: nil)
        tasks[draft.id] = Task { @MainActor [weak self] in
            defer {
                if self?.attempts[draft.id] == attempt {
                    self?.tasks[draft.id] = nil
                    self?.attempts[draft.id] = nil
                    self?.activeSessionIDs.remove(draft.id)
                    self?.generationStages[draft.id] = nil
                }
            }
            DiaryFlowAudit.record("generation_started", session: draft.id.uuidString,
                fields: ["storyCharacters": String(story.count), "inputEdited": String(story != draft.storyText), "events": String(draft.events.count)])
            let generator = ObservationDiaryGenerator(auditID: draft.id.uuidString)
            let progress = generator.$activityMessage.sink { [weak self] message in
                guard self?.attempts[draft.id] == attempt else { return }
                self?.generationStages[draft.id] = message
            }
            defer { progress.cancel() }
            await generator.generate(story: story, rawTranscript: draft.text, memory: "",
                events: draft.events, dizzyEvents: draft.dizzyEvents,
                variation: draft.wordingVariation, fallbackEmotion: .idle)
            guard !Task.isCancelled, self?.attempts[draft.id] == attempt else { return }
            if let output = generator.result?.observation, !output.diary.isEmpty {
                let saved = store.updateDiary(sessionID: draft.id, title: output.title, diary: output.diary, cardDiary: output.cardDiary, replacingExisting: replacingExisting)
                if !saved {
                    self?.generationErrors[draft.id] = store.storageError ?? "작성한 일지를 저장하지 못했어요. 원문은 보관돼 있어요."
                }
                DiaryFlowAudit.record("diary_result_saved", session: draft.id.uuidString,
                    fields: ["confirmedSaved": String(saved),
                        "fullCharacters": String(output.diary.count), "cardCharacters": String(output.cardDiary?.count ?? 0),
                        "usedFallback": String(output.usedSafeWording)])
            } else {
                // Availability is not a generation outcome. Never show "can create"
                // as the explanation for a nil/cancelled result.
                let message = generator.errorMessage ?? "일지 작성이 중단됐어요. 발화 원문은 보관돼 있으니 다시 시도해 주세요."
                self?.generationErrors[draft.id] = message
                DiaryFlowAudit.record("diary_generation_failed", session: draft.id.uuidString,
                    fields: ["reason": message])
                store.setDiaryError(sessionID: draft.id,
                    message: message)
            }
        }
    }

    func ensureDiary(for memory: Memory, store: MemoryStore) {
        guard !memory.hasSavedDiary, memory.diaryError == nil,
              let draft = store.diaryDraft(for: memory),
              store.recordSession(draft, at: memory.date, memoryID: memory.id) else { return }
        generate(draft, store: store)
    }

    func cancelAll() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        attempts.removeAll()
        activeSessionIDs.removeAll()
        generationStages.removeAll()
    }
}
