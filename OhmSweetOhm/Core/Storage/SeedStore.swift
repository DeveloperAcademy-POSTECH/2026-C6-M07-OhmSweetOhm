import Combine
import Foundation

/// One app-wide, persistent inventory. All awards are serialized on the main actor.
@MainActor
final class SeedStore: ObservableObject {
    static let dailyLimit = 10
    static let testCarrotEventID = "ut-b.test-carrot"
    enum AwardResult: Equatable { case added, duplicate, dailyLimit, ignored, storageFailure }

    @Published private(set) var seeds: [Seed] = []
    @Published private(set) var storageError: String?
    private let fileURL: URL
    private var canWrite = true

    var availableSeeds: [Seed] { seeds.filter { $0.consumedAt == nil } }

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
        seeds.filter { calendar.isDate($0.occurredAt, inSameDayAs: date) }.count
    }

    @discardableResult
    func prepareTestCarrot() -> AwardResult {
        record(SeedEvent(eventID: Self.testCarrotEventID, evidence: nil,
                         emotion: .happy, occurredAt: .now, source: .nameCall,
                         utterance: "실제 발화 내용"))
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
              seeds[index].consumedAt == nil else { return false }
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
