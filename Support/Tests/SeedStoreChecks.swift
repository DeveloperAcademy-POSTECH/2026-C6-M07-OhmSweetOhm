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
            let aSampleURL = directory.appending(path: "a-onboarding.json")
            let aSamples = SeedStore(fileURL: aSampleURL)
            let sample = aSamples.prepareAOnboardingCarrot()!
            precondition(sample.snack == .carrot && sample.consumedAt == nil)
            precondition(aSamples.availableSeeds.count == 1)
            precondition(aSamples.count(on: .now) == 0, "Onboarding sample must not consume the daily quota")
            precondition(aSamples.prepareAOnboardingCarrot()?.id == sample.id)
            let aReload = SeedStore(fileURL: aSampleURL)
            precondition(aReload.prepareAOnboardingCarrot()?.id == sample.id)
            precondition(aReload.consume(sample.id))
            precondition(aReload.prepareAOnboardingCarrot()?.id == sample.id)
            precondition(aReload.availableSeeds.isEmpty, "Returning must not refill a consumed sample")
            precondition(aReload.resetAll())
            precondition(aReload.prepareAOnboardingCarrot()?.id != sample.id)
            precondition(aReload.availableSeeds.count == 1, "Reset must enable a fresh onboarding sample")
            let aStoryURL = directory.appending(path: "a-story.json")
            let aStory = SeedStore(fileURL: aStoryURL)
            precondition(aStory.record(event("a-lunch", .story, .happy, date: .now,
                                            utterance: "점심에 비빔밥 먹었어")) == .added)
            let memoryCarrot = aStory.prepareAOnboardingCarrot()!
            precondition(memoryCarrot.utterance == "점심에 비빔밥 먹었어")
            precondition(memoryCarrot.evidence == "테스트 발화" && memoryCarrot.emotion == .happy)
            precondition(blocked.prepareAOnboardingCarrot() == nil)

        }
        print("PASS: reward mapping, persisted quota, midnight rollover, one-time feeding, retained story, concurrent duplicate drops and safe storage failures")
    }
}
