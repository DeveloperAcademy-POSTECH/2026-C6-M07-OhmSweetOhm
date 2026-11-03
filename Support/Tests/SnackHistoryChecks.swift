import Foundation

@main struct SnackHistoryChecks {
    @MainActor static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let harvest = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!
        let yesterday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 23, minute: 59))!
        let today = yesterday.addingTimeInterval(120)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "seeds.json")
        let store = SeedStore(fileURL: file)
        let sources: [(SeedSource, Emotion)] = [(.offerHand, .happy), (.offerHand, .happy), (.story, .disappointed), (.story, .happy)]
        for (index, pair) in sources.enumerated() {
            precondition(store.record(SeedEvent(eventID: "history-\(index)", evidence: "함께한 이야기",
                                               emotion: pair.1, occurredAt: harvest, source: pair.0,
                                               utterance: "그날 나눈 원래 발화"), calendar: calendar) == .added)
        }
        let first = store.seeds[0].id
        let second = store.seeds[1].id
        let third = store.seeds[2].id
        precondition(store.consume(first, at: today))
        precondition(store.consume(second, at: today.addingTimeInterval(10)))
        precondition(store.consume(third, at: yesterday))
        precondition(!store.consume(first, at: today), "Repeated feeding cannot create duplicate history")
        precondition(store.availableSeeds.count == 1 && store.availableSeeds[0].snack == .onion)
        let days = SnackHistory.days(from: store.seeds, calendar: calendar)
        precondition(days.count == 2)
        precondition(calendar.isDate(days[0].date, inSameDayAs: today), "Group by eating date, not harvest")
        precondition(days[0].seeds.map(\.id) == [second, first], "Newest feeding first; repeated interactions remain separate cards")
        precondition(days[0].count(of: .carrot) == 2 && days[0].count(of: .onion) == 0)
        precondition(days[1].count(of: .hay) == 1)
        precondition(days[0].seeds.allSatisfy { $0.occurredAt == harvest && $0.utterance == "그날 나눈 원래 발화" })
        let reloaded = SeedStore(fileURL: file)
        precondition(SnackHistory.days(from: reloaded.seeds, calendar: calendar).map(\.date) == days.map(\.date))
        precondition(reloaded.availableSeeds.count == 1 && reloaded.count(on: harvest, calendar: calendar) == 4)
        precondition(SnackHistory.days(from: reloaded.availableSeeds, calendar: calendar).isEmpty)
        precondition(reloaded.consume(reloaded.availableSeeds[0].id, at: today.addingTimeInterval(30)))
        precondition(reloaded.availableSeeds.isEmpty && reloaded.seeds.count == 4,
                     "Eating the last snack must show an empty fridge while retaining all history")
        precondition(SnackHistory.days(from: reloaded.seeds, calendar: calendar).flatMap(\.seeds).count == 4)
        print("PASS: eaten snacks leave inventory, group by local consumption date and retain stories after reload")
    }
}
