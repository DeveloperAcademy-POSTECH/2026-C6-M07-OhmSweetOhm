import Combine
import Foundation

/// One app-wide, persistent inventory. All awards are serialized on the main actor.
@MainActor
final class SeedStore: ObservableObject {
    static let dailyLimit = 10
    static let aHandOnboardingSnackEventID = "ut-a.onboarding-offerhand-snack"
    static let aHandOnboardingEventID = "ut-a.onboarding-offerhand"
    static let legacyAOnboardingEventIDs: Set<String> = ["ut-a.onboarding-carrot", "ut-a.onboarding-eaten-carrot"]
    static let testCarrotEventID = "ut-b.test-carrot"
    enum AwardResult: Equatable { case added, duplicate, dailyLimit, ignored, storageFailure }

    @Published private(set) var seeds: [Seed] = []
    @Published private(set) var storageError: String?
    private let fileURL: URL
    private var canWrite = true

    /// Oldest acquisition first; equal timestamps retain ledger insertion order.
    var availableSeeds: [Seed] {
        seeds.enumerated()
            .filter { $0.element.consumedAt == nil && $0.element.hardwareFeedID == nil }
            .sorted {
                if $0.element.occurredAt != $1.element.occurredAt {
                    return $0.element.occurredAt < $1.element.occurredAt
                }
                return $0.offset < $1.offset
            }
            .map(\.element)
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? URL.applicationSupportDirectory
            .appending(path: "OhmSweetOhm/seeds.json")
        guard FileManager.default.fileExists(atPath: self.fileURL.path) else { return }
        do {
            seeds = try JSONDecoder().decode([Seed].self, from: Data(contentsOf: self.fileURL))
        } catch {
            // Preserve an unreadable file instead of overwriting existing inventory.
            canWrite = false
            storageError = "간식 기록을 불러오지 못했어요. 기존 파일은 보존했어요."
        }
    }

    /// Persist the empty ledger before clearing the visible inventory and quota.
    @discardableResult
    func resetAll() -> Bool {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode([Seed]()).write(to: fileURL, options: .atomic)
            seeds = []
            storageError = nil
            canWrite = true
            return true
        } catch {
            storageError = "초기화하지 못했어요. 저장 공간을 확인하고 다시 시도해 주세요."
            return false
        }
    }

    func count(on date: Date, calendar: Calendar = .current) -> Int {
        seeds.filter {
            !Self.legacyAOnboardingEventIDs.contains($0.eventID)
                && $0.eventID != Self.aHandOnboardingEventID
                && $0.eventID != Self.aHandOnboardingSnackEventID
                && !$0.eventID.hasPrefix("ut-a.memory/")
                && calendar.isDate($0.occurredAt, inSameDayAs: date)
        }.count
    }

    /// An available carrot for the A tutorial's snack list, separate from history.
    func prepareAHandOnboardingSnack() -> Seed? {
        prepareAHandOnboardingCarrot(eventID: Self.aHandOnboardingSnackEventID, eaten: false)
    }

    /// One already-eaten carrot for the A tutorial's “손” interaction.
    func prepareAHandOnboardingHistory() -> Seed? {
        prepareAHandOnboardingCarrot(eventID: Self.aHandOnboardingEventID, eaten: true)
    }

    private func prepareAHandOnboardingCarrot(eventID: String, eaten: Bool) -> Seed? {
        if let existing = seeds.first(where: { $0.eventID == eventID }) { return existing }
        guard canWrite else { return nil }
        let now = Date.now
        let carrot = Seed(id: UUID(), eventID: eventID,
                          evidence: "손", emotion: .happy, occurredAt: now,
                          source: .offerHand, snack: .carrot,
                          consumedAt: eaten ? now : nil, utterance: "손")
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(seeds + [carrot]).write(to: fileURL, options: .atomic)
            seeds.append(carrot)
            storageError = nil
            return carrot
        } catch {
            storageError = "온보딩 손 교감 간식을 저장하지 못했어요. 다시 시도해 주세요."
            return nil
        }
    }

    /// Use a real story captured in this attached session. Never substitute sample
    /// dialogue or another session's latest story when speech was not captured.
    func prepareAConversationMemory(storyID: UUID, eatenCarrotID: UUID? = nil) -> Seed? {
        guard canWrite else { return nil }
        guard let story = seeds.first(where: { $0.id == storyID }), story.source == .story,
              !Self.legacyAOnboardingEventIDs.contains(story.eventID),
              !story.eventID.hasPrefix("ut-a.memory/"),
              let spokenText = [story.utterance, story.evidence].compactMap({ $0 })
                .first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            storageError = "이번 교감에서 저장된 이야기를 찾지 못했어요. 양파카에게 다시 이야기해 주세요."
            return nil
        }
        let eventID = "ut-a.memory/\(story.eventID)"
        let existing = eatenCarrotID.flatMap { id in
            seeds.first { $0.id == id && $0.snack == .carrot && $0.consumedAt != nil }
        } ?? seeds.first { $0.eventID == eventID }
        let memory = Seed(id: existing?.id ?? UUID(), eventID: existing?.eventID ?? eventID,
                          evidence: story.evidence, emotion: story.emotion,
                          occurredAt: existing?.occurredAt ?? story.occurredAt,
                          source: .story, snack: .carrot,
                          consumedAt: existing?.consumedAt ?? .now, utterance: spokenText)
        // Also migrate away from the placeholder records made by older A builds.
        let updated = seeds.filter {
            !Self.legacyAOnboardingEventIDs.contains($0.eventID) && $0.id != memory.id
        } + [memory]
        do {
            try JSONEncoder().encode(updated).write(to: fileURL, options: .atomic)
            seeds = updated
            storageError = nil
            return memory
        } catch {
            storageError = "이야기가 담긴 당근 기록을 저장하지 못했어요. 다시 시도해 주세요."
            return nil
        }
    }

    @discardableResult
    func prepareTestCarrot() -> AwardResult {
        record(SeedEvent(eventID: Self.testCarrotEventID, evidence: nil,
                         emotion: .happy, occurredAt: .now, source: .nameCall,
                         utterance: "손"))
    }

    /// B's completion reward carries the actual story and emotion into a carrot.
    func prepareMemoryCarrot(from story: Seed) -> Seed? {
        let eventID = "ut-b.memory/\(story.eventID)"
        if let existing = seeds.first(where: { $0.eventID == eventID }) { return existing }
        guard canWrite, seeds.contains(where: { $0.id == story.id }), story.source == .story,
              count(on: .now) < Self.dailyLimit else { return nil }
        let carrot = Seed(id: UUID(), eventID: eventID, evidence: story.evidence,
                          emotion: story.emotion, occurredAt: .now, source: .story,
                          snack: .carrot, utterance: story.utterance)
        do {
            try JSONEncoder().encode(seeds + [carrot]).write(to: fileURL, options: .atomic)
            seeds.append(carrot)
            storageError = nil
            return carrot
        } catch {
            storageError = "기억이 담긴 당근을 저장하지 못했어요. 다시 시도해 주세요."
            return nil
        }
    }

    /// Only the UT sample's story can be edited; real conversation records stay intact.
    @discardableResult
    func updateTestCarrotUtterance(_ id: UUID, text: String) -> Bool {
        guard canWrite, let index = seeds.firstIndex(where: { $0.id == id }),
              seeds[index].eventID == Self.testCarrotEventID else { return false }
        var updated = seeds
        updated[index].utterance = text
        do {
            try JSONEncoder().encode(updated).write(to: fileURL, options: .atomic)
            seeds = updated
            storageError = nil
            return true
        } catch {
            storageError = "이야기를 저장하지 못했어요. 다시 입력해 주세요."
            return false
        }
    }

    /// Retain the story and daily award ledger, but remove this item from edible inventory.
    @discardableResult
    func consume(_ id: UUID, at date: Date = .now) -> Bool {
        guard canWrite, let index = seeds.firstIndex(where: { $0.id == id }),
              seeds[index].consumedAt == nil, seeds[index].hardwareFeedID == nil else { return false }
        var updated = seeds
        updated[index].consumedAt = date
        do {
            try JSONEncoder().encode(updated).write(to: fileURL, options: .atomic)
            seeds = updated
            storageError = nil
            return true
        } catch {
            storageError = "간식 사용을 저장하지 못했어요. 다시 시도해 주세요."
            return false
        }
    }

    /// Persist a reservation before sending. An ambiguous disconnect never frees it automatically.
    func reserveOldestSnack(requestID: UUID) -> Seed? {
        guard canWrite, !seeds.contains(where: { $0.hardwareFeedID != nil }),
              let oldest = availableSeeds.first,
              let index = seeds.firstIndex(where: { $0.id == oldest.id }) else { return nil }
        var updated = seeds
        updated[index].hardwareFeedID = requestID
        guard saveHardwareFeeding(updated) else { return nil }
        return updated[index]
    }

    @discardableResult
    func finishHardwareFeeding(requestID: UUID, accepted: Bool, at date: Date = .now) -> Bool {
        guard canWrite, let index = seeds.firstIndex(where: { $0.hardwareFeedID == requestID }) else { return false }
        var updated = seeds
        updated[index].hardwareFeedID = nil
        if accepted { updated[index].consumedAt = date }
        return saveHardwareFeeding(updated)
    }

    private func saveHardwareFeeding(_ updated: [Seed]) -> Bool {
        do {
            try JSONEncoder().encode(updated).write(to: fileURL, options: .atomic)
            seeds = updated
            storageError = nil
            return true
        } catch {
            storageError = "NFC 먹이기 기록을 저장하지 못했어요."
            return false
        }
    }

    @discardableResult
    func record(_ event: SeedEvent, calendar: Calendar = .current) -> AwardResult {
        guard let snack = event.snack else { return .ignored }
        guard !seeds.contains(where: { $0.eventID == event.eventID }) else { return .duplicate }
        guard count(on: event.occurredAt, calendar: calendar) < Self.dailyLimit else { return .dailyLimit }
        guard canWrite else { return .storageFailure }

        let seed = Seed(id: UUID(), eventID: event.eventID, evidence: event.evidence,
                        emotion: event.emotion, occurredAt: event.occurredAt,
                        source: event.source, snack: snack, utterance: event.utterance)
        let updated = seeds + [seed]
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(updated).write(to: fileURL, options: .atomic)
            seeds = updated
            storageError = nil
            return .added
        } catch {
            storageError = "간식을 저장하지 못했어요. 저장 공간을 확인해 주세요."
            return .storageFailure
        }
    }
}
