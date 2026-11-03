import Combine
import Foundation

/// One app-wide, persistent inventory. All awards are serialized on the main actor.
@MainActor
final class SeedStore: ObservableObject {
    static let dailyLimit = 10
    enum AwardResult: Equatable { case added, duplicate, dailyLimit, ignored, storageFailure }

    @Published private(set) var seeds: [Seed] = []
    @Published private(set) var storageError: String?
    private let fileURL: URL
    private var canWrite = true

    var availableSeeds: [Seed] { seeds.filter { $0.consumedAt == nil && $0.hardwareFeedID == nil } }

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

    func count(on date: Date, calendar: Calendar = .current) -> Int {
        seeds.filter { calendar.isDate($0.occurredAt, inSameDayAs: date) }.count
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
    func reserveOldestCarrot(requestID: UUID) -> Seed? {
        guard canWrite, !seeds.contains(where: { $0.hardwareFeedID != nil }),
              let index = seeds.indices.filter({
                  seeds[$0].snack == .carrot && seeds[$0].consumedAt == nil && seeds[$0].hardwareFeedID == nil
              }).min(by: {
                  if seeds[$0].occurredAt != seeds[$1].occurredAt { return seeds[$0].occurredAt < seeds[$1].occurredAt }
                  return $0 < $1
              }), seeds[index].emotion.rawValue <= 6 else { return nil }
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
