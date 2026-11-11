import Foundation

@main struct DetachedMemoryChecks {
    @MainActor static func main() throws {
        let suite = "oso.detached.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = URL.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let seeds = SeedStore(fileURL: directory.appending(path: "seeds.json"))
        let event = SeedEvent(eventID: "session/speech/1", evidence: "즐거워", emotion: .happy,
                              occurredAt: .now, source: .story, utterance: "오늘 친구를 만났어")
        _ = seeds.record(event)
        let originalLedger = seeds.seeds
        let store = MemoryStore(defaults: defaults)
        store.connect(to: seeds)
        precondition(store.memories.count == 1 && !store.memories[0].isExample)
        let legacy = store.memories[0]
        let legacyDraft = store.diaryDraft(for: legacy)!
        precondition(legacyDraft.id == seeds.seeds[0].id)
        precondition(legacyDraft.events[0].eventID == event.eventID)
        precondition(legacyDraft.text == event.utterance)
        var transcript = AttachedObservationTranscript()
        transcript.record("오늘 친구를", isFinal: false, utteranceID: 1)
        transcript.record("오늘 친구를 만났어", isFinal: true, utteranceID: 1)
        transcript.recordEvent(event)
        transcript.recordEvent(SeedEvent(eventID: "hand", evidence: nil, emotion: .happy,
                                         occurredAt: .now, source: .offerHand))
        let draft = transcript.draft()
        precondition(store.recordSession(draft, photoFilename: "auto-photo.jpg"))
        precondition(MemoryStore(defaults: defaults).memories[0].photoFilename == "auto-photo.jpg")
        precondition(store.recordSession(draft))
        precondition(store.memories.count == 1) // ledger events covered by the session are not duplicated
        precondition(MemoryStore(defaults: defaults).memories[0].observationDiary == nil)
        store.setDiaryError(sessionID: draft.id, message: "모델 준비 중")
        precondition(store.memories[0].observationDiary == nil)
        precondition(store.memories[0].rawTranscript == draft.text)
        let failedReload = MemoryStore(defaults: defaults)
        precondition(failedReload.memories[0].diaryError == "모델 준비 중")
        precondition(!failedReload.hasSavedDiary(sessionID: draft.id), "Generation errors must not become fixed diary prose")
        precondition(store.setEditedStoryText(sessionID: draft.id, text: "오늘 친구를 만나 즐거웠어"))
        let editedReload = MemoryStore(defaults: defaults)
        precondition(editedReload.editedStoryText(sessionID: draft.id) == "오늘 친구를 만나 즐거웠어")
        precondition(editedReload.memories[0].rawTranscript == draft.text)
        precondition(!editedReload.hasSavedDiary(sessionID: draft.id))
        store.setDiaryError(sessionID: draft.id, message: nil)
        precondition(store.memories[0].diaryError == nil && store.memories[0].rawTranscript == draft.text)
        precondition(store.updateDiary(sessionID: draft.id, title: "오늘의 기억", diary: "친구 이야기를 들었다.", cardDiary: "지구인이 친구를 만났단다. 나도 궁금하다!"))
        let restored = MemoryStore(defaults: defaults)
        restored.connect(to: seeds)
        precondition(restored.memories.count == 1)
        precondition(store.hasSavedDiary(sessionID: draft.id))
        // Opening or a late generation callback must not replace an existing result.
        precondition(!restored.updateDiary(sessionID: draft.id, title: "바뀐 제목", diary: "다른 내용", cardDiary: "달라진 카드"))
        restored.setDiaryError(sessionID: draft.id, message: "늦게 도착한 실패")
        let reopened = MemoryStore(defaults: defaults)
        precondition(reopened.memories[0].title == "오늘의 기억")
        precondition(reopened.memories[0].observationDiary == "친구 이야기를 들었다.")
        precondition(reopened.memories[0].cardDiary == "지구인이 친구를 만났단다. 나도 궁금하다!")
        precondition(reopened.memories[0].diaryError == nil)
        let memory = restored.memories[0]
        precondition(memory.note == "친구 이야기를 들었다.")
        precondition(memory.observationDiary == "친구 이야기를 들었다.")
        precondition(memory.diaryError == nil)
        precondition(memory.title == "오늘의 기억")
        precondition(memory.cardDiary == "지구인이 친구를 만났단다. 나도 궁금하다!")
        precondition(memory.diaryVersion == MemoryStore.currentDiaryVersion)
        precondition(memory.orbArtwork == "YangpacaHappy")
        var oldArtwork = memory
        oldArtwork.artwork = "YangpacaAngry"
        precondition(oldArtwork.orbArtwork == "YangpacaAngry")
        precondition(memory.rawTranscript == draft.text)
        let captured = try JSONDecoder().decode(AttachedObservationDraft.self, from: memory.sessionData!)
        precondition(captured.id == draft.id && captured.events.count == 2)
        precondition(captured.utterances[0].text == "오늘 친구를 만났어")
        precondition(seeds.seeds.map(\.id) == originalLedger.map(\.id))
        precondition(seeds.availableSeeds.count == originalLedger.count)
        precondition(restored.setPhoto(filename: "session-photo.jpg", for: memory.id))
        precondition(MemoryStore(defaults: defaults).memories[0].photoFilename == "session-photo.jpg")
        // Previously generated diaries have no dedicated field in the old schema.
        var oldRecord = restored.memories[0]
        oldRecord.observationDiary = nil
        defaults.set(try JSONEncoder().encode([oldRecord]), forKey: "oso.detached.memories.v1")
        precondition(MemoryStore(defaults: defaults).memories[0].observationDiary == oldRecord.note)
        restored.updateDiary(sessionID: draft.id, title: "새 관찰", diary: "다시 생각해보니 지구인의 하루가 더 궁금해졌다.", cardDiary: "다시 생각해보니 지구인의 하루가 더 궁금해졌다.", replacingExisting: true)
        let retried = MemoryStore(defaults: defaults).memories[0]
        precondition(retried.title == "새 관찰" && retried.rawTranscript == draft.text)
        precondition(retried.photoFilename == "session-photo.jpg")
        precondition(retried.editedStoryText == "오늘 친구를 만나 즐거웠어")
        precondition(restored.setEditedStoryText(sessionID: draft.id, text: nil))
        precondition(MemoryStore(defaults: defaults).memories[0].editedStoryText == nil)
        precondition(MemoryStore(defaults: defaults).memories[0].rawTranscript == draft.text)
        let count = restored.memories.count
        precondition(restored.recordSession(AttachedObservationTranscript().draft()))
        precondition(restored.memories.count == count)
        precondition(restored.lastDetachedAt != nil)
        let photoOnly = AttachedObservationTranscript().draft()
        precondition(restored.recordSession(photoOnly, photoFilename: "photo-only.jpg"))
        precondition(restored.memories.count == count + 1)
        let photoReload = MemoryStore(defaults: defaults).memories.first { $0.id == photoOnly.id.uuidString }!
        precondition(photoReload.photoFilename == "photo-only.jpg")
        precondition(photoReload.sessionData == nil, "A photo-only visit must not show an endless diary spinner")
        precondition(!photoReload.note.isEmpty)
        var wishTranscript = AttachedObservationTranscript()
        wishTranscript.record("윙크", isFinal: true, utteranceID: 1)
        let wishDraft = wishTranscript.draft()
        precondition(restored.recordSession(wishDraft, photoFilename: "wish-photo.jpg", completedWishID: "wink"))
        let wishReload = MemoryStore(defaults: defaults)
        precondition(wishReload.completedWishIDs.contains("wink"))
        let achieved = wishReload.memories.first { $0.id == wishDraft.id.uuidString }!
        precondition(achieved.isSpecial && achieved.completedWishTitle == "윙크하기")
        precondition(achieved.photoFilename == "wish-photo.jpg")
        wishReload.updateDiary(sessionID: wishDraft.id, title: "윙크한 날", diary: "함께 윙크했다.")
        precondition(MemoryStore(defaults: defaults).completedWishIDs.contains("wink"))
        precondition(WarpWish.all.map(\.id) == ["greeting", "wink", "hand", "goodNews"])
        let onboardingDraft = AttachedObservationTranscript().draft()
        precondition(restored.recordSession(onboardingDraft, photoFilename: "first-meeting.jpg", isOnboardingSession: true))
        let firstMeetingStore = MemoryStore(defaults: defaults)
        let firstMeeting = firstMeetingStore.memories.first { $0.id == onboardingDraft.id.uuidString }!
        let firstDiary = "지구인이 내 이름을 불러줬다! 앞으로 더 자주 불러줬으면 좋겠다"
        precondition(firstMeeting.title == "양파카의 관찰 일지")
        precondition(firstMeeting.note == firstDiary && firstMeeting.observationDiary == firstDiary)
        precondition(firstMeeting.cardDiary == firstDiary && firstMeeting.hasSavedDiary)
        precondition(firstMeeting.photoFilename == "first-meeting.jpg" && !firstMeeting.isSpecial)
        firstMeetingStore.updateDiary(sessionID: onboardingDraft.id, title: "자동 생성", diary: "다른 내용")
        precondition(MemoryStore(defaults: defaults).memories.first { $0.id == onboardingDraft.id.uuidString }?.observationDiary == firstDiary)
        precondition(restored.resetAll())
        precondition(MemoryStore(defaults: defaults).memories.isEmpty)
        let corrupt = Data("unreadable existing records".utf8)
        defaults.set(corrupt, forKey: "oso.detached.memories.v1")
        let unreadable = MemoryStore(defaults: defaults)
        precondition(unreadable.storageError != nil)
        precondition(!unreadable.recordSession(draft))
        precondition(defaults.data(forKey: "oso.detached.memories.v1") == corrupt)
        print("PASS: detached session persistence, transcript recovery, diary updates, deduplication, ledger preservation, empty visits and corrupt storage")
    }
}
