import Foundation

@main struct NFCFeedingChecks {
    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "inventory.json")
        let store = SeedStore(fileURL: url)
        let uid = Data([4,0xDC,0x93,0x82,0x49,0x24,0x90])
        let tag = Data([1,0x20,0,0,0,1]) + uid
        precondition(NFCFeedingProtocol.decode(tag) == .tag(sequence: 1, uid: uid))
        precondition(NFCFeedingProtocol.decode(tag.dropLast()) == nil)
        precondition(NFCFeedingProtocol.decode(Data([1,0x20,0,0,0,1,4,0,0,0,0,0,0])) == nil)
        precondition(NFCFeedingProtocol.feed(sequence: 1, emotion: .angry) == Data([1,0x21,0,0,0,1,6]))
        precondition(NFCFeedingProtocol.feed(sequence: 1, emotion: .expectation) == nil)
        for registeredUID in NFCFeedingProtocol.carrotUIDs {
            precondition(NFCFeedingProtocol.decode(Data([1, 0x20, 0x12, 0x34, 0x56, 0x78]) + registeredUID)
                == .tag(sequence: 0x12345678, uid: registeredUID))
        }
        precondition(NFCFeedingProtocol.decode(Data([1, 0x22, 0x12, 0x34, 0x56, 0x78, 1]))
            == .acknowledgement(sequence: 0x12345678, accepted: true))
        precondition(NFCFeedingProtocol.decode(Data([1, 0x22, 0, 0, 0, 1, 0]))
            == .acknowledgement(sequence: 1, accepted: false))
        precondition(NFCFeedingProtocol.decode(Data([1, 0x22, 0, 0, 0, 1, 2])) == nil)
        precondition(NFCFeedingProtocol.decode(Data([1, 3, 1])) == nil)
        let id = UUID()
        precondition(store.reserveOldestCarrot(requestID: id) == nil)
        let now = Date()
        // Deliberately insert in reverse chronological order, with different stored emotions.
        for (name, emotion, date) in [("new", Emotion.happy, now), ("old", .angry, now.addingTimeInterval(-1))] {
            precondition(store.record(SeedEvent(eventID: name, evidence: nil, emotion: emotion, occurredAt: date, source: .fist)) == .added)
        }
        let oldest = store.reserveOldestCarrot(requestID: id)!
        precondition(oldest.eventID == "old" && oldest.emotion == .angry)
        precondition(store.reserveOldestCarrot(requestID: UUID()) == nil)
        precondition(!store.consume(oldest.id))
        let reloaded = SeedStore(fileURL: url)
        precondition(reloaded.seeds.first(where: { $0.id == oldest.id })?.hardwareFeedID == id)
        precondition(!reloaded.availableSeeds.contains(where: { $0.id == oldest.id }))
        precondition(!reloaded.finishHardwareFeeding(requestID: UUID(), accepted: true))
        precondition(reloaded.finishHardwareFeeding(requestID: id, accepted: false))
        precondition(reloaded.availableSeeds.count == 2)
        let secondID = UUID()
        precondition(reloaded.reserveOldestCarrot(requestID: secondID)?.id == oldest.id)
        precondition(reloaded.finishHardwareFeeding(requestID: secondID, accepted: true))
        precondition(!reloaded.finishHardwareFeeding(requestID: secondID, accepted: true))
        precondition(reloaded.availableSeeds.count == 1)
        precondition(reloaded.seeds.first(where: { $0.id == oldest.id })?.consumedAt != nil)
        let unsupported = SeedStore(fileURL: directory.appending(path: "unsupported.json"))
        precondition(unsupported.record(SeedEvent(eventID: "first", evidence: nil, emotion: .expectation,
            occurredAt: now, source: .fist)) == .added)
        precondition(unsupported.record(SeedEvent(eventID: "second", evidence: nil, emotion: .happy,
            occurredAt: now, source: .fist)) == .added)
        precondition(unsupported.reserveOldestCarrot(requestID: UUID()) == nil)
        precondition(unsupported.availableSeeds.count == 2)
        let tied = SeedStore(fileURL: directory.appending(path: "tied.json"))
        for name in ["first", "second"] {
            precondition(tied.record(SeedEvent(eventID: name, evidence: nil, emotion: .happy,
                occurredAt: now, source: .offerHand)) == .added)
        }
        precondition(tied.reserveOldestCarrot(requestID: UUID())?.eventID == "first")
        let failedSave = SeedStore(fileURL: directory.appending(path: "failed-save.json"))
        precondition(failedSave.record(SeedEvent(eventID: "saved", evidence: nil, emotion: .happy,
            occurredAt: now, source: .offerHand)) == .added)
        try FileManager.default.removeItem(at: directory.appending(path: "failed-save.json"))
        try FileManager.default.createDirectory(at: directory.appending(path: "failed-save.json"), withIntermediateDirectories: true)
        precondition(failedSave.reserveOldestCarrot(requestID: UUID()) == nil)
        precondition(failedSave.availableSeeds.count == 1)
        let corruptURL = directory.appending(path: "corrupt.json")
        let corrupt = Data("unreadable inventory".utf8)
        try corrupt.write(to: corruptURL)
        let broken = SeedStore(fileURL: corruptURL)
        precondition(broken.reserveOldestCarrot(requestID: UUID()) == nil)
        let preserved = try Data(contentsOf: corruptURL)
        precondition(preserved == corrupt)
        print("PASS: UID validation, exact emotion, FIFO inventory, durable reservation, duplicate ACK and rejection")
    }
}
