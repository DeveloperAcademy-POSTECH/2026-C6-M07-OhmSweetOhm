import Foundation

@main struct SeedStoreChecks {
    @MainActor static func main() async throws {
        do {
            let defaultsSuite = "oso-onboarding-reset-\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: defaultsSuite)!
            defer { defaults.removePersistentDomain(forName: defaultsSuite) }
            let onboardingKeys = [AppPreferences.hasCompletedUTKey, AppPreferences.hasCompletedNamingKey,
                                  AppPreferences.hasCompletedBFeedingIntroKey, AppPreferences.hasCompletedBInteractionGuideKey]
            for key in onboardingKeys { defaults.set(true, forKey: key) }
            defaults.set(UTMode.b.rawValue, forKey: AppPreferences.selectedUTModeKey)
            defaults.set("초코", forKey: AppPreferences.yampacaNameKey)
            defaults.set(123.0, forKey: AppPreferences.firstMeetingDateKey)
            AppPreferences.reset(defaults: defaults)
            for key in onboardingKeys { precondition(defaults.object(forKey: key) == nil) }
            precondition(defaults.object(forKey: AppPreferences.selectedUTModeKey) == nil)
            precondition(defaults.object(forKey: AppPreferences.firstMeetingDateKey) == nil)
            precondition(AppPreferences.petName(defaults: defaults) == AppPreferences.defaultPetName)
        }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "seeds.json")
        let sampleURL = directory.appending(path: "sample.json")
        let sampleStore = SeedStore(fileURL: sampleURL)
        precondition(sampleStore.prepareTestCarrot() == .added)
        precondition(sampleStore.prepareTestCarrot() == .duplicate)
        let sample = sampleStore.availableSeeds[0]
        precondition(sample.snack == .carrot)
        precondition(sampleStore.updateTestCarrotUtterance(sample.id, text: "오늘 만나서 반가워"))
        precondition(SeedStore(fileURL: sampleURL).availableSeeds[0].utterance == "오늘 만나서 반가워")
        precondition(sampleStore.consume(sample.id))
        let eatenSample = SeedStore(fileURL: sampleURL).seeds[0]
        precondition(FeedingMemoryContent.text(for: eatenSample) == "오늘 만나서 반가워",
                     "The rising memory must use the edited story after feeding")
        precondition(FeedingMemoryContent.artwork(for: eatenSample.emotion) == "YangpacaHappy")
        precondition(sampleStore.prepareTestCarrot() == .duplicate, "Eaten samples must not reappear")
        precondition(sampleStore.availableSeeds.isEmpty)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23, minute: 59))!
        func event(_ id: String, _ source: SeedSource, _ emotion: Emotion, date: Date? = nil, utterance: String? = nil) -> SeedEvent {
            SeedEvent(eventID: id, evidence: source == .fist ? nil : "테스트 발화",
                      emotion: emotion, occurredAt: date ?? day, source: source, utterance: utterance)
        }
        let store = SeedStore(fileURL: url)
        let originalUtterance = "나 오늘 커피 마셨는데 맛있었어"
        let example = [event("hand1", .offerHand, .happy), event("coffee", .story, .happy, utterance: originalUtterance),
                       event("hand2", .offerHand, .happy), event("sad", .story, .disappointed)]
        for item in example { precondition(store.record(item, calendar: calendar) == .added) }
        precondition(!store.updateTestCarrotUtterance(store.seeds[0].id, text: "교체"),
                     "Real interaction records cannot be edited as test samples")
        precondition(store.seeds.map(\.snack) == [.carrot, .onion, .carrot, .hay])
        let memoryStore = SeedStore(fileURL: directory.appending(path: "memory.json"))
        precondition(memoryStore.record(example[1], calendar: calendar) == .added)
        let story = memoryStore.seeds[0]
        let memoryCarrot = memoryStore.prepareMemoryCarrot(from: story)!
        precondition(memoryCarrot.snack == .carrot && memoryCarrot.emotion == story.emotion)
        precondition(memoryCarrot.utterance == originalUtterance && memoryCarrot.evidence == story.evidence)
        precondition(memoryStore.prepareMemoryCarrot(from: story)?.id == memoryCarrot.id)
        precondition(memoryStore.seeds.count == 2, "Reopening the popup cannot duplicate the reward")
        precondition(SeedStore(fileURL: directory.appending(path: "memory.json")).seeds.last?.id == memoryCarrot.id)
        precondition(store.record(example[0], calendar: calendar) == .duplicate)
        precondition(store.record(event("fist", .fist, .angry), calendar: calendar) == .added)
        precondition(store.seeds.last?.snack == .carrot && store.seeds.last?.evidence == nil)
        for emotion in [Emotion.idle, .questioned, .surprised] {
            precondition(store.record(event("ignore-\(emotion)", .story, emotion), calendar: calendar) == .ignored)
        }
        for index in 0..<5 {
            precondition(store.record(event("extra-\(index)", .story, .expectation), calendar: calendar) == .added)
        }
        precondition(store.count(on: day, calendar: calendar) == 10)
        precondition(store.record(event("eleventh", .wink, .happy), calendar: calendar) == .dailyLimit)

        let reloaded = SeedStore(fileURL: url)
        precondition(reloaded.seeds.count == 10 && reloaded.seeds.first?.id == store.seeds.first?.id)
        precondition(reloaded.record(example[0], calendar: calendar) == .duplicate)
        let fedID = reloaded.seeds[0].id
        let fedAt = day.addingTimeInterval(15)
        precondition(reloaded.consume(fedID, at: fedAt))
        precondition(!reloaded.consume(fedID, at: fedAt), "a snack can only be eaten once")
        precondition(!reloaded.consume(UUID()), "foreign drag payloads cannot consume inventory")
        precondition(reloaded.availableSeeds.count == 9 && reloaded.seeds.count == 10)
        precondition(reloaded.count(on: day, calendar: calendar) == 10, "feeding never refunds today's award quota")
        precondition(reloaded.record(event("after-feeding", .wink, .happy), calendar: calendar) == .dailyLimit)
        let afterFeeding = SeedStore(fileURL: url)
        precondition(afterFeeding.availableSeeds.count == 9)
        precondition(afterFeeding.seeds.first?.consumedAt == fedAt)
        precondition(afterFeeding.seeds.first?.evidence == "테스트 발화", "eating retains the original story")
        precondition(afterFeeding.seeds[1].utterance == originalUtterance)
        precondition(FeedingMemoryContent.text(for: afterFeeding.seeds[1]) == originalUtterance)
        precondition(FeedingMemoryContent.text(for: afterFeeding.seeds[0]) == "테스트 발화", "legacy seeds retain evidence fallback")
        precondition(FeedingMemoryContent.text(for: afterFeeding.seeds[4]) == "주먹 동작으로 함께 교감했어요")
        precondition(FeedingMemoryContent.artwork(for: afterFeeding.seeds[4].emotion) == "YangpacaAngry")
        precondition(FeedingMemoryContent.artwork(for: afterFeeding.seeds[1].emotion) == "YangpacaHappy")
        let tomorrow = day.addingTimeInterval(120)
        precondition(reloaded.count(on: tomorrow, calendar: calendar) == 0)
        precondition(reloaded.record(event("tomorrow", .nameCall, .happy, date: tomorrow), calendar: calendar) == .added)
        precondition(reloaded.count(on: day, calendar: calendar) == 10)
        precondition(reloaded.seeds.first?.occurredAt == day && reloaded.seeds.first?.evidence == "테스트 발화")

        let concurrent = SeedStore(fileURL: directory.appending(path: "concurrent.json"))
        let events = (0..<20).map { event("parallel-\($0)", .story, .happy) }
        await withTaskGroup(of: Void.self) { group in
            for item in events {
                group.addTask { @MainActor in concurrent.record(item, calendar: calendar) }
            }
        }
        precondition(concurrent.seeds.count == 10)
        let repeatedID = concurrent.seeds[0].id
        let successes = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<20 {
                group.addTask { @MainActor in concurrent.consume(repeatedID) }
            }
            var count = 0
            for await succeeded in group { if succeeded { count += 1 } }
            return count
        }
        precondition(successes == 1 && concurrent.availableSeeds.count == 9)

        let corruptURL = directory.appending(path: "corrupt.json")
        let corruptData = Data("invalid original inventory".utf8)
        try corruptData.write(to: corruptURL)
        let corrupt = SeedStore(fileURL: corruptURL)
        precondition(corrupt.record(example[0], calendar: calendar) == .storageFailure)
        let retained = try Data(contentsOf: corruptURL)
        precondition(retained == corruptData)

        let blockedURL = directory.appending(path: "blocked")
        try Data().write(to: blockedURL)
        let blocked = SeedStore(fileURL: blockedURL.appending(path: "seeds.json"))
        precondition(blocked.record(example[0], calendar: calendar) == .storageFailure)
        precondition(blocked.seeds.isEmpty)

        let failedConsumeURL = directory.appending(path: "failed-consume.json")
        let failedConsume = SeedStore(fileURL: failedConsumeURL)
        precondition(failedConsume.record(example[0], calendar: calendar) == .added)
        try FileManager.default.removeItem(at: failedConsumeURL)
        try FileManager.default.createDirectory(at: failedConsumeURL, withIntermediateDirectories: true)
        precondition(!failedConsume.consume(failedConsume.seeds[0].id))
        precondition(failedConsume.availableSeeds.count == 1, "failed persistence must not remove a snack")
        precondition(reloaded.resetAll())
        precondition(reloaded.seeds.isEmpty && reloaded.availableSeeds.isEmpty)
        precondition(reloaded.count(on: day, calendar: calendar) == 0,
                     "Reset must also clear the daily quota")
        precondition(SeedStore(fileURL: url).seeds.isEmpty, "Reset must survive relaunch")
        precondition(reloaded.record(example[0], calendar: calendar) == .added,
                     "A new session must award snacks after reset")
        precondition(corrupt.resetAll(), "Explicit reset may replace unreadable inventory")
        precondition(corrupt.record(example[0], calendar: calendar) == .added)
        precondition(!blocked.resetAll(), "A failed disk write must report reset failure")
        precondition(!failedConsume.resetAll())
        precondition(failedConsume.seeds.count == 1,
                     "Failed reset must preserve the in-memory inventory")

        let suiteName = "oso-reset-check-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("콩이", forKey: AppPreferences.yampacaNameKey)
        defaults.set(true, forKey: AppPreferences.hasCompletedUTKey)
        defaults.set(true, forKey: AppPreferences.hasCompletedNamingKey)
        defaults.set(123.0, forKey: AppPreferences.firstMeetingDateKey)
        AppPreferences.reset(defaults: defaults)
        precondition(AppPreferences.petName(defaults: defaults) == AppPreferences.defaultPetName)
        precondition(!defaults.bool(forKey: AppPreferences.hasCompletedUTKey))
        precondition(defaults.object(forKey: AppPreferences.firstMeetingDateKey) == nil)

        do {
            let file = directory.appending(path: "a-real-conversation.json")
            let store = SeedStore(fileURL: file)
            let utterance = "오늘 점심에 비빔밥을 먹었는데 정말 맛있었어"
            precondition(store.record(event("a-real-lunch", .story, .happy,
                                            date: .now, utterance: utterance)) == .added)
            let story = store.seeds[0]
            let memory = store.prepareAConversationMemory(storyID: story.id)!
            precondition(memory.utterance == utterance && memory.evidence == story.evidence)
            precondition(memory.emotion == story.emotion && memory.consumedAt != nil)
            precondition(SnackHistory.days(from: store.seeds).first?.seeds.first?.id == memory.id)
            precondition(store.availableSeeds.contains { $0.id == story.id },
                         "The original story snack remains available for the later feeding step")
            precondition(store.count(on: .now) == 1, "The memory copy must not consume another award")
            precondition(store.prepareAConversationMemory(storyID: story.id)?.id == memory.id)
            let reloaded = SeedStore(fileURL: file)
            precondition(reloaded.prepareAConversationMemory(storyID: story.id)?.id == memory.id)
            precondition(SnackHistory.days(from: reloaded.seeds).first?.seeds.count == 1)
            precondition(reloaded.prepareAConversationMemory(storyID: UUID()) == nil,
                         "Missing speech must not be replaced with a sample or another conversation")
            precondition(reloaded.resetAll())
            precondition(reloaded.prepareAConversationMemory(storyID: story.id) == nil)
            precondition(reloaded.seeds.isEmpty)
        }
        do {
            let store = SeedStore(fileURL: directory.appending(path: "a-existing-eaten.json"))
            precondition(store.record(event("real-carrot", .offerHand, .happy, date: .now)) == .added)
            let carrot = store.seeds[0]
            precondition(store.consume(carrot.id))
            precondition(store.record(event("real-negative-lunch", .story, .disappointed,
                                            date: .now, utterance: "오늘 점심은 너무 짜서 속상했어")) == .added)
            let story = store.seeds.last!
            let memory = store.prepareAConversationMemory(storyID: story.id, eatenCarrotID: carrot.id)!
            precondition(memory.id == carrot.id && memory.consumedAt != nil)
            precondition(memory.utterance == story.utterance && memory.emotion == .disappointed)
            precondition(SnackHistory.days(from: store.seeds).first?.seeds.count == 1,
                         "An actually eaten carrot must be updated, not duplicated")
        }
        do {
            let file = directory.appending(path: "a-placeholder-migration.json")
            let legacy = Seed(id: UUID(), eventID: "ut-a.onboarding-eaten-carrot", evidence: "가짜 예시",
                              emotion: .happy, occurredAt: .now, source: .story, snack: .carrot,
                              consumedAt: .now, utterance: "온보딩 체험용 이야기")
            try JSONEncoder().encode([legacy]).write(to: file)
            let store = SeedStore(fileURL: file)
            precondition(store.prepareAConversationMemory(storyID: legacy.id) == nil)
            precondition(store.record(event("migration-real", .story, .happy, date: .now,
                                            utterance: "친구랑 점심 먹어서 즐거웠어")) == .added)
            let actual = store.seeds.last!
            precondition(store.prepareAConversationMemory(storyID: actual.id) != nil)
            precondition(!store.seeds.contains { SeedStore.legacyAOnboardingEventIDs.contains($0.eventID) })
        }
        do {
            let file = directory.appending(path: "a-hand-onboarding-history.json")
            let store = SeedStore(fileURL: file)
            let hand = store.prepareAHandOnboardingHistory()!
            let history = SnackHistory.days(from: store.seeds)
            precondition(history.count == 1 && Calendar.current.isDateInToday(history[0].date))
            precondition(history[0].seeds.count == 1 && history[0].count(of: .carrot) == 1)
            precondition(FeedingMemoryContent.text(for: history[0].seeds[0]) == "손")
            precondition(hand.source == .offerHand && hand.emotion == .happy)
            precondition(store.availableSeeds.isEmpty && store.count(on: .now) == 0)
            precondition(!store.consume(hand.id))
            precondition(store.prepareAHandOnboardingHistory()?.id == hand.id)
            let reloaded = SeedStore(fileURL: file)
            precondition(reloaded.prepareAHandOnboardingHistory()?.id == hand.id)
            precondition(SnackHistory.days(from: reloaded.seeds)[0].seeds.count == 1)
            precondition(reloaded.resetAll())
            precondition(reloaded.prepareAHandOnboardingHistory()?.id != hand.id)
            precondition(blocked.prepareAHandOnboardingHistory() == nil)
        }
        do {
            let file = directory.appending(path: "a-hand-archive.json")
            let store = SeedStore(fileURL: file)
            let history = store.prepareAHandOnboardingHistory()!
            let snack = store.prepareAHandOnboardingSnack()!
            precondition(snack.id != history.id)
            precondition(store.availableSeeds.count == 1 && store.availableSeeds[0].id == snack.id)
            precondition(FeedingMemoryContent.text(for: snack) == "손" && snack.snack == .carrot)
            precondition(SnackHistory.days(from: store.seeds)[0].seeds.count == 1)
            precondition(store.count(on: .now) == 0)
            let reloaded = SeedStore(fileURL: file)
            precondition(reloaded.prepareAHandOnboardingSnack()?.id == snack.id)
            precondition(reloaded.availableSeeds.count == 1)
            precondition(reloaded.consume(snack.id))
            precondition(reloaded.prepareAHandOnboardingSnack()?.id == snack.id)
            precondition(reloaded.availableSeeds.isEmpty, "Reopening the archive must not refill the sample")
            precondition(SnackHistory.days(from: reloaded.seeds)[0].seeds.count == 2)
            precondition(reloaded.resetAll())
            precondition(reloaded.prepareAHandOnboardingSnack()?.id != snack.id)
            precondition(blocked.prepareAHandOnboardingSnack() == nil)
        }
        print("PASS: reward mapping, persisted quota, midnight rollover, one-time feeding, retained story, concurrent duplicate drops and safe storage failures")
    }
}
