import Combine
import Foundation

/// Owns generation tasks beyond the lifetime of a sheet or home screen.
@MainActor
final class ObservationDiaryService: ObservableObject {
    @Published private(set) var activeSessionIDs: Set<UUID> = []
    @Published private(set) var generationErrors: [UUID: String] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]

    func generate(_ draft: AttachedObservationDraft, store: MemoryStore, replacingExisting: Bool = false) {
        guard tasks[draft.id] == nil, (replacingExisting || !store.hasSavedDiary(sessionID: draft.id)),
              !draft.text.isEmpty || draft.hasInteractions else { return }
        let story = store.editedStoryText(sessionID: draft.id) ?? draft.storyText
        activeSessionIDs.insert(draft.id)
        generationErrors[draft.id] = nil
        store.setDiaryError(sessionID: draft.id, message: nil)
        tasks[draft.id] = Task { @MainActor [weak self] in
            defer { self?.tasks[draft.id] = nil; self?.activeSessionIDs.remove(draft.id) }
            DiaryFlowAudit.record("generation_started", session: draft.id.uuidString,
                fields: ["storyCharacters": String(story.count), "inputEdited": String(story != draft.storyText), "events": String(draft.events.count)])
            let generator = ObservationDiaryGenerator(auditID: draft.id.uuidString)
            await generator.generate(story: story, rawTranscript: draft.text, memory: "",
                events: draft.events, dizzyEvents: draft.dizzyEvents,
                variation: draft.wordingVariation, fallbackEmotion: .idle)
            guard !Task.isCancelled else { return }
            if let output = generator.result?.observation, !output.diary.isEmpty {
                store.updateDiary(sessionID: draft.id, title: output.title, diary: output.diary, cardDiary: output.cardDiary, replacingExisting: replacingExisting)
                DiaryFlowAudit.record("diary_result_saved", session: draft.id.uuidString,
                    fields: ["confirmedSaved": String(store.hasSavedDiary(sessionID: draft.id)),
                        "fullCharacters": String(output.diary.count), "cardCharacters": String(output.cardDiary?.count ?? 0),
                        "usedFallback": String(output.usedSafeWording)])
            } else {
                self?.generationErrors[draft.id] = generator.errorMessage ?? generator.availabilityMessage
                DiaryFlowAudit.record("diary_generation_failed", session: draft.id.uuidString,
                    fields: ["reason": generator.errorMessage ?? generator.availabilityMessage])
                store.setDiaryError(sessionID: draft.id,
                    message: generator.errorMessage ?? generator.availabilityMessage)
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
        activeSessionIDs.removeAll()
    }
}
