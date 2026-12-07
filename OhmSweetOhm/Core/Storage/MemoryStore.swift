import SwiftUI
import Combine
import Foundation

struct Memory: Identifiable, Codable {
    var id: String
    var date: Date
    var title: String
    var note: String
    var response: String
    var artwork: String
    var isExample: Bool
    var isDemo: Bool = false
    var photoFilename: String? = nil
    var addedAt: Date? = nil
    /// Optional display data supplied by the integrating app; no mission/transcript processing here.
    var missionPhotoFilename: String? = nil
    var completedWishTitle: String? = nil
    var heardPhrases: [String]? = nil
    var keywords: [String]? = nil
    var sourceEventIDs: [String]? = nil
    var rawTranscript: String? = nil
    var sessionData: Data? = nil
    var observationDiary: String? = nil
    var cardDiary: String? = nil
    var diaryVersion: Int? = nil
    var diaryError: String? = nil
    /// User-edited input for the next diary attempt; captured speech is immutable.
    var editedStoryText: String? = nil

    var hasSavedDiary: Bool {
        !(observationDiary?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    /// Temporary artwork for photo-less orbs, using the original emotion assets.
    var orbArtwork: String {
        if !artwork.isEmpty { return artwork }
        guard let data = sessionData,
              let draft = try? JSONDecoder().decode(AttachedObservationDraft.self, from: data) else {
            return FeedingMemoryContent.artwork(for: .idle)
        }
        let emotions = draft.events.map { ($0.occurredAt, $0.emotion) }
            + draft.dizzyEvents.map { ($0.occurredAt, $0.emotion) }
        return FeedingMemoryContent.artwork(for: emotions.max { $0.0 < $1.0 }?.1 ?? .idle)
    }

}

struct WarpWish: Identifiable {
    let id: String
    let title: String
    let icon: String
    /// One character voice per wish; the list keeps its concise action title.
    var thought: String {
        switch id {
        case "greeting": "지구인이 나랑 눈을 마주보고 인사해줬으면 좋겠어."
        case "wink": "나 윙크 잘 하는데! 지구인도 할 수 있으려나?"
        case "hand": "내 손, 작고 폭신하지? 지구인 손도 한번 잡아보고 싶어!"
        case "fist": "내 주먹도 제법 씩씩하지? 지구인, 나랑 주먹 인사 해볼래!"
        case "goodNews": "오늘 무슨 좋은 일이 있었어? 네가 신나면 내 귀도 쫑긋해져!"
        case "hideAndSeek": "지구인, 어디 숨었어? 내가 꼭 찾을 거야! 숨바꼭질하자!"
        default: "지구인과 하고 싶은 게 또 생겼어! \(title), 나랑 같이 해줄래?"
        }
    }
    var invitation: String { thought }
    static let all = [
        WarpWish(id: "greeting", title: "눈을 보고 다정하게 인사하기", icon: "hand.wave"),
        WarpWish(id: "wink", title: "윙크하기", icon: "face.smiling"),
        WarpWish(id: "hand", title: "손 내밀기", icon: "hand.raised"),
        WarpWish(id: "goodNews", title: "좋았던 일 얘기하기", icon: "bubble.left.and.bubble.right")
    ]
}

@MainActor
/// Detached presentation records backed by real host sessions and the reward ledger.
final class MemoryStore: ObservableObject {
    /// Read the retired flag only to preserve achievements from older saved records.
    private struct LegacyWishMemory: Decodable {
        let id: String
        let response: String
        let isSpecial: Bool?
    }
    /// Bundled showcase diaries belong only to the daytime app and survive reset.
    static var daytimeSamples: [Memory] {
        #if DAYTIME
        let entries = [
            ("처음 만난 날", "오늘 갑자기 다른 세상에 떨어졌다. 눈을 감았다 뜨니까 처음보는 무언가가 앞에 있었다. 나를 반겨주는 것 같았다."),
            ("이상한 소리", "오늘 지구인이 갑자기 큰 소리로 웃었다. 나도 따라 웃어봤다. 왜 웃는지는 아직 모르겠다."),
            ("지구인의 비밀", "오늘 지구인이 한숨을 푹 쉬었다. 무슨 일이 있는 걸까?")
        ]
        return entries.enumerated().map { index, entry in
            // Descending dates keep the supplied photo order in the gallery.
            let date = Date(timeIntervalSince1970: 1_795_057_200 - Double(index) * 86_400)
            return Memory(id: "daytime-sample/\(index + 1)", date: date,
                title: entry.0, note: entry.1, response: "양파카 관찰일지",
                artwork: "DaytimeDiarySample\(index + 1)", isExample: true,
                addedAt: date, observationDiary: entry.1, cardDiary: entry.1,
                diaryVersion: currentDiaryVersion)
        }
        #else
        return []
        #endif
    }

    static let currentDiaryVersion = 5
    @Published var memories: [Memory]
    @Published var storageError: String?
    /// Input from the owning app, used only to choose a home animation.
    @Published var lastDetachedAt: Date?
    private static let key = "oso.detached.memories.v1"
    private static let favoritesKey = "oso.detached.memoryFavorites.v1"
    private static let deletedKey = "oso.detached.deletedMemories.v1"
    @Published private var favoriteIDs: [String] = []
    @Published private var deletedIDs: Set<String> = []
    private let defaults: UserDefaults
    private var persistedRecords: [Memory] = []
    private var ledgerRecords: [Memory] = []
    private var ledgerSeeds: [Seed] = []
    private var canWrite = true
    private var seedSubscription: AnyCancellable?
    private let detachedKey = "oso.detached.lastDate"
    init(defaults: UserDefaults = .standard, records: [Memory]? = nil, detachedAt: Date? = nil) {
        self.defaults = defaults
        favoriteIDs = defaults.stringArray(forKey: Self.favoritesKey) ?? []
        deletedIDs = Set(defaults.stringArray(forKey: Self.deletedKey) ?? [])
        lastDetachedAt = detachedAt
        if let records {
            memories = records
        } else if let data = defaults.data(forKey: Self.key) {
            do {
                memories = try JSONDecoder().decode([Memory].self, from: data)
                let legacy = (try? JSONDecoder().decode([LegacyWishMemory].self, from: data)) ?? []
                for record in legacy where record.isSpecial == true {
                    guard let index = memories.firstIndex(where: { $0.id == record.id }),
                          memories[index].completedWishTitle == nil,
                          let wish = WarpWish.all.first(where: { $0.id == record.response }) else { continue }
                    memories[index].completedWishTitle = wish.title
                }
            }
            catch {
                memories = []
                canWrite = false
                storageError = "기억을 불러오지 못했어요. 기존 기록은 보존했어요."
            }
        } else {
            memories = []
        }
        for index in memories.indices where memories[index].observationDiary == nil {
            guard let data = memories[index].sessionData,
                  let draft = try? JSONDecoder().decode(AttachedObservationDraft.self, from: data) else { continue }
            let paragraphs = ObservationInteractionNarration.paragraphs(events: draft.events,
                dizzyEvents: draft.dizzyEvents, variation: draft.wordingVariation)
            let original = ([draft.text] + paragraphs).filter { !$0.isEmpty }.joined(separator: "\n\n")
            if memories[index].note != original, !memories[index].note.isEmpty {
                memories[index].observationDiary = memories[index].note
            }
        }
        if records == nil {
            let samples = Self.daytimeSamples
            let sampleIDs = Set(samples.map(\.id))
            memories = memories.filter { !sampleIDs.contains($0.id) } + samples
        }
        persistedRecords = memories
        if lastDetachedAt == nil { lastDetachedAt = defaults.object(forKey: detachedKey) as? Date }
        // Migrate old flattened example orbs to an independent photo layer.
        for index in memories.indices where memories[index].artwork.hasPrefix("Memory") {
            memories[index].artwork = memories[index].isExample ? "SampleMemoryPhoto" : ""
        }
    }
    /// The host ledger remains the source of truth for rewards and feeding.
    func connect(to seeds: SeedStore) {
        seedSubscription = seeds.$seeds.sink { [weak self] values in
            guard let self else { return }
            self.ledgerSeeds = values
            self.ledgerRecords = values.map { seed in
                Memory(id: "seed/" + seed.id.uuidString, date: seed.occurredAt,
                       title: ObservationInteractionNarration.title(for: seed.source),
                       note: FeedingMemoryContent.text(for: seed),
                       response: ObservationInteractionNarration.emotionTitle(seed.emotion),
                       artwork: FeedingMemoryContent.artwork(for: seed.emotion), isExample: false,
                       addedAt: seed.occurredAt, heardPhrases: [seed.utterance ?? seed.evidence ?? ""],
                       sourceEventIDs: [seed.eventID])
            }
            self.refreshRecords()
        }
    }

    private func refreshRecords() {
        let covered = Set(persistedRecords.flatMap { $0.sourceEventIDs ?? [] })
        let storedIDs = Set(persistedRecords.map(\.id))
        memories = persistedRecords + ledgerRecords.filter { record in
            !storedIDs.contains(record.id) && !(record.sourceEventIDs ?? []).contains { covered.contains($0) }
        }
    }

    @discardableResult
    func recordSession(_ draft: AttachedObservationDraft?, at date: Date = .now, memoryID: String? = nil, photoFilename: String? = nil, completedWishID: String? = nil, isOnboardingSession: Bool = false) -> Bool {
        // Empty visits still inform the home animation, without inventing a memory.
        guard let draft, isOnboardingSession || !draft.text.isEmpty || draft.hasInteractions || photoFilename != nil else {
            lastDetachedAt = date
            defaults.set(date, forKey: detachedKey)
            return true
        }
        guard !persistedRecords.contains(where: { Self.sessionID(for: $0) == draft.id }) else { return true }
        let paragraphs = ObservationInteractionNarration.paragraphs(events: draft.events,
            dizzyEvents: draft.dizzyEvents, variation: draft.wordingVariation)
        let hasStory = isOnboardingSession || !draft.text.isEmpty || draft.hasInteractions
        let note = hasStory ? ([draft.text] + paragraphs).filter { !$0.isEmpty }.joined(separator: "\n\n")
            : "함께한 순간을 사진으로 남겼어요."
        var record = Memory(id: memoryID ?? draft.id.uuidString, date: date,
            title: hasStory ? "양파카의 관찰 일지" : "함께한 순간",
            note: note, response: "함께 교감한 기억", artwork: "", isExample: false,
            addedAt: date, heardPhrases: draft.utterances.map(\.text),
            sourceEventIDs: draft.events.map(\.eventID), rawTranscript: draft.text,
            sessionData: hasStory ? (try? JSONEncoder().encode(draft)) : nil)
        if isOnboardingSession {
            let diary = "지구인이 내 이름을 불러줬다! 앞으로 더 자주 불러줬으면 좋겠다"
            record.note = diary
            record.observationDiary = diary
            record.cardDiary = diary
            record.diaryVersion = Self.currentDiaryVersion
        }
        if let wish = WarpWish.all.first(where: { $0.id == completedWishID }) {
            record.response = wish.id
            record.completedWishTitle = wish.title
        }
        record.photoFilename = photoFilename
        if let previousRecord = persistedRecords.first(where: { $0.id == record.id }) {
            record.photoFilename = previousRecord.photoFilename ?? photoFilename
            record.missionPhotoFilename = previousRecord.missionPhotoFilename
            record.completedWishTitle = record.completedWishTitle ?? previousRecord.completedWishTitle
        }
        let updated = persistedRecords.filter { $0.id != record.id } + [record]
        let previous = memories
        memories = updated
        guard save() else { memories = previous; return false }
        persistedRecords = updated
        if memoryID == nil {
            lastDetachedAt = date
            defaults.set(date, forKey: detachedKey)
        }
        refreshRecords()
        return true
    }

    @discardableResult
    func updateDiary(sessionID: UUID, title: String, diary: String, cardDiary: String? = nil, replacingExisting: Bool = false) -> Bool {
        guard !diary.isEmpty, let index = persistedRecords.firstIndex(where: { Self.sessionID(for: $0) == sessionID }) else { return false }
        // Automatic callbacks cannot replace a completed diary. A user-requested retry can.
        guard replacingExisting || !persistedRecords[index].hasSavedDiary else { return false }
        let previous = persistedRecords[index]
        persistedRecords[index].title = title
        persistedRecords[index].note = diary
        persistedRecords[index].observationDiary = diary
        persistedRecords[index].cardDiary = cardDiary
        persistedRecords[index].diaryVersion = cardDiary == nil ? 1 : Self.currentDiaryVersion
        persistedRecords[index].diaryError = nil
        refreshRecords()
        if !save() { persistedRecords[index] = previous; refreshRecords(); return false }
        return true
    }

    func hasSavedDiary(sessionID: UUID) -> Bool {
        persistedRecords.contains { Self.sessionID(for: $0) == sessionID && $0.hasSavedDiary }
    }

    private static func sessionID(for memory: Memory) -> UUID? {
        if let data = memory.sessionData,
           let draft = try? JSONDecoder().decode(AttachedObservationDraft.self, from: data) { return draft.id }
        return UUID(uuidString: memory.id)
    }

    /// Old reward records can also become diaries using their original event data.
    func diaryDraft(for memory: Memory) -> AttachedObservationDraft? {
        if let data = memory.sessionData {
            return try? JSONDecoder().decode(AttachedObservationDraft.self, from: data)
        }
        guard let seed = ledgerSeeds.first(where: { "seed/" + $0.id.uuidString == memory.id }) else { return nil }
        let spoken = seed.utterance ?? seed.evidence ?? ""
        let event = SeedEvent(eventID: seed.eventID, evidence: seed.evidence, emotion: seed.emotion,
            occurredAt: seed.occurredAt, source: seed.source, utterance: seed.utterance)
        return AttachedObservationDraft(id: seed.id, text: spoken, hasUnfinishedSpeech: false,
            utterances: spoken.isEmpty ? [] : [ObservationUtterance(id: 1, text: spoken, isFinal: true)],
            events: [event])
    }

    func editedStoryText(sessionID: UUID) -> String? {
        persistedRecords.first { Self.sessionID(for: $0) == sessionID }?.editedStoryText
    }

    @discardableResult
    func setEditedStoryText(sessionID: UUID, text: String?) -> Bool {
        guard let index = persistedRecords.firstIndex(where: { Self.sessionID(for: $0) == sessionID }) else { return false }
        let previous = persistedRecords[index]
        persistedRecords[index].editedStoryText = text
        refreshRecords()
        if !save() { persistedRecords[index] = previous; refreshRecords(); return false }
        return true
    }

    func setDiaryError(sessionID: UUID, message: String?) {
        guard let index = persistedRecords.firstIndex(where: { Self.sessionID(for: $0) == sessionID }),
              !persistedRecords[index].hasSavedDiary else { return }
        let previous = persistedRecords[index]
        persistedRecords[index].diaryError = message
        refreshRecords()
        if !save() { persistedRecords[index] = previous; refreshRecords() }
    }

    @discardableResult
    func resetAll() -> Bool {
        let previous = memories
        memories = Self.daytimeSamples
        guard save() else { memories = previous; return false }
        persistedRecords = memories
        ledgerRecords = []
        lastDetachedAt = nil
        defaults.removeObject(forKey: detachedKey)
        favoriteIDs = []
        deletedIDs = []
        defaults.removeObject(forKey: Self.favoritesKey)
        defaults.removeObject(forKey: Self.deletedKey)
        return true
    }

    /// Presentation deletion does not change the reward ledger or wish achievements.
    var visibleMemories: [Memory] { memories.filter { !deletedIDs.contains($0.id) } }

    func isFavorite(_ memory: Memory) -> Bool { favoriteIDs.contains(memory.id) }

    /// All visible favorites, most recently liked first, for the paged gallery.
    var favoriteMemories: [Memory] {
        let visible = Dictionary(visibleMemories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return favoriteIDs.compactMap { visible[$0] }
    }

    /// The home shelf has four slots; the gallery can show every favorite.
    var homeFavoriteMemories: [Memory] { Array(favoriteMemories.prefix(4)) }

    func toggleFavorite(_ memory: Memory) {
        guard canWrite, visibleMemories.contains(where: { $0.id == memory.id }) else { return }
        if favoriteIDs.contains(memory.id) { favoriteIDs.removeAll { $0 == memory.id } }
        else { favoriteIDs.insert(memory.id, at: 0) }
        defaults.set(favoriteIDs, forKey: Self.favoritesKey)
    }

    @discardableResult
    func deleteMemory(_ memory: Memory) -> Bool {
        guard canWrite, visibleMemories.contains(where: { $0.id == memory.id }) else { return false }
        // Keep a tombstone so reconnecting the seed ledger cannot restore the orb.
        deletedIDs.insert(memory.id)
        favoriteIDs.removeAll { $0 == memory.id }
        defaults.set(Array(deletedIDs).sorted(), forKey: Self.deletedKey)
        defaults.set(favoriteIDs, forKey: Self.favoritesKey)
        return true
    }

    /// Home orb and diary always share the same latest real, visible memory.
    var latestHomeMemory: Memory? { Memory.latestCreated(in: visibleMemories) }

    var recent: Memory? {
        visibleMemories.max { ($0.addedAt ?? $0.date) < ($1.addedAt ?? $1.date) }
    }
    var latestAddedAt: Date? { visibleMemories.filter { !$0.isExample }.map { $0.addedAt ?? $0.date }.max() }
    func recentMemory(now: Date = Date()) -> Memory? {
        visibleMemories.filter { !$0.isExample && (0..<7200).contains(now.timeIntervalSince($0.addedAt ?? $0.date)) }
            .max { ($0.addedAt ?? $0.date) < ($1.addedAt ?? $1.date) }
    }
    /// "오늘 Attach 했는지" for the home bubble: a Detach time from the host app, or a real
    /// (non-example) memory added today, both in the local calendar day of `now`.
    func attachedToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if let lastDetachedAt, calendar.isDate(lastDetachedAt, inSameDayAs: now) { return true }
        return memories.contains { !$0.isExample && calendar.isDate($0.addedAt ?? $0.date, inSameDayAs: now) }
    }
    var completedWishIDs: Set<String> { Set(memories.filter { !$0.isExample && $0.completedWishTitle != nil }.map(\.response)) }
    @discardableResult
    func setPhoto(filename: String, for memoryID: String, mission: Bool = false) -> Bool {
        guard let index = memories.firstIndex(where: { $0.id == memoryID }) else { return false }
        let previous = memories[index]
        if mission { memories[index].missionPhotoFilename = filename }
        else { memories[index].photoFilename = filename }
        guard save() else { memories[index] = previous; return false }
        persistedRecords = memories.filter { !$0.id.hasPrefix("seed/") || $0.sessionData != nil || $0.photoFilename != nil || $0.missionPhotoFilename != nil }
        return true
    }
    @discardableResult
    private func save() -> Bool {
        guard canWrite else {
            storageError = "기억 저장소를 확인해 주세요. 기존 기록은 보존했어요."
            return false
        }
        do {
            defaults.set(try JSONEncoder().encode(memories.filter { !$0.id.hasPrefix("seed/") || $0.sessionData != nil || $0.photoFilename != nil || $0.missionPhotoFilename != nil }), forKey: Self.key)
            return true
        } catch {
            storageError = "기록을 저장하지 못했어요. 다시 시도해 주세요."
            return false
        }
    }
}

extension Memory {
    static func latestCreated(in memories: [Memory]) -> Memory? {
        memories.filter { !$0.isExample }.max {
            let lhs = $0.addedAt ?? $0.date
            let rhs = $1.addedAt ?? $1.date
            return lhs == rhs ? $0.id < $1.id : lhs < rhs
        }
    }

    /// Home bubble text candidates, longest first. Cuts only after a whole sentence
    /// ending in "…다" (e.g. "흔들었다"), then appends "...". The full note comes first.
    var bubbleCandidates: [String] {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var ends: [String.Index] = []
        var i = text.startIndex
        while i < text.endIndex {
            let next = text.index(after: i)
            let c = text[i]
            if c == "\n" || (".?!".contains(c) && (next == text.endIndex || !".?!".contains(text[next]))) {
                ends.append(c == "\n" ? i : next)
            }
            i = next
        }
        var heads: [String] = []
        for end in ends.reversed() where end < text.endIndex {
            var head = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            while let last = head.last, ".?!".contains(last) { head.removeLast() }
            if !head.isEmpty, heads.last != head { heads.append(head) }
        }
        // Prefer "…다" sentence ends; casual notes without them cut at any sentence end.
        let preferred = heads.filter { $0.hasSuffix("다") }
        return [text] + (preferred.isEmpty ? heads : preferred).map { $0 + "..." }
    }
}
