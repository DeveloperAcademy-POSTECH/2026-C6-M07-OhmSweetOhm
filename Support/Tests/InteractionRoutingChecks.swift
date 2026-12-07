import Foundation
import CoreGraphics

/// Host-only speech adapter: the production coordinator and intelligence run
/// unchanged, with microphone recognition replaced by deterministic callbacks.
@MainActor final class GreetingSpeechController {
    private(set) var utteranceID: UInt64 = 0
    let captureTiming = SpeechCaptureTiming(startedAt: nil, endedAt: nil)
    private var onUtterance: ((String, Bool, UInt64) -> Void)?
    private var onTranscriptChanged: ((String, UInt64) -> Void)?
    private var onDiaryTranscript: ((String, Bool, UInt64) -> Void)?
    private var onVoiceActivity: ((Bool) -> Void)?
    func start(onWord: @escaping @MainActor (TimeInterval) -> Void,
               onUtterance: @escaping @MainActor (String, Bool, UInt64) -> Void,
               onTranscriptChanged: @escaping @MainActor (String, UInt64) -> Void,
               onVoiceActivity: @escaping @MainActor (Bool) -> Void,
               onVoiceScale: @escaping @MainActor (Double) -> Void = { _ in },
               onDiaryTranscript: @escaping @MainActor (String, Bool, UInt64) -> Void = { _, _, _ in }) async {
        self.onUtterance = onUtterance
        self.onTranscriptChanged = onTranscriptChanged
        self.onVoiceActivity = onVoiceActivity
        self.onDiaryTranscript = onDiaryTranscript
    }
    func utter(_ text: String, id: UInt64, isFinal: Bool = true) {
        utteranceID = id
        onDiaryTranscript?(text, isFinal, id)
        onTranscriptChanged?(text, id)
        onUtterance?(text, isFinal, id)
    }
    func preview(_ text: String, id: UInt64) {
        utteranceID = id
        onDiaryTranscript?(text, false, id)
        onTranscriptChanged?(text, id)
    }
    func finishForDiary() async { stop() }
    func stop() { onUtterance = nil; onTranscriptChanged = nil; onVoiceActivity = nil; onDiaryTranscript = nil }
}

@main struct InteractionRoutingChecks {
    @MainActor static func main() async throws {
        try await checkSeedEvents()
        try await checkNameCalls()
        await checkGuidedSpeechIsolation()
        await checkImmediateNameGuidance()
        var prompts = 0
        var expressions: [CharacterExpressionRequest] = []
        var speechEmotion: Emotion = .happy
        let brain = EmotionIntelligenceController(infer: { _ in
            prompts += 1
            return speechEmotion
        }, unavailableReason: { nil }, usesHandContext: false)
        let interaction = GreetingInteractionController(intelligence: brain)
        func start() async {
            await interaction.start(onGreeting: { expressions.append(.emotion(.greeting)) },
                                    onAngry: { expressions.append(.emotion(.angry)) },
                                    onOfferhand: { expressions.append(.action(.offerHand)) },
                                    onSurprised: { expressions.append(.emotion(.surprised)) },
                                    onEmotion: { expressions.append(.emotion($0)) })
        }
        await start()
        let scareTime = ProcessInfo.processInfo.systemUptime
        let raisedHands: [HandTrackingTarget.Candidate] = [0.2, 0.8].map {
            .init(center: .init(x: $0, y: 0.8), area: 0.04, isRaisedHand: true)
        }
        interaction.receiveRaisedHands(raisedHands, face: .init(x: 0.5, y: 0.7), at: scareTime - 0.14)
        interaction.receiveRaisedHands(raisedHands, face: .init(x: 0.5, y: 0.7), at: scareTime)
        assert(expressions.isEmpty, "Raised hands alone must not startle")
        interaction.speech.preview("워!", id: 900)
        interaction.speech.utter("워!", id: 900, isFinal: false)
        interaction.speech.utter("워!", id: 900)
        assert(expressions == [.emotion(.surprised)] && prompts == 0,
               "Two raised hands and scare speech must synchronously route Surprised once without inference")
        interaction.speech.utter("안녕", id: 901)
        assert(expressions.count == 1, "Scare reaction must retain expression protection")
        interaction.stop()
        expressions.removeAll()
        await start()
        // Open-hand movement never submits inference or changes expressions.
        let began = ProcessInfo.processInfo.systemUptime
        for frame in 0 ... 30 {
            let point = CGPoint(x: frame % 2 == 0 ? 0.2 : 0.8, y: 0.5)
            interaction.receiveFist(.init(center: point, area: 0.02, isFist: false),
                                    at: began + Double(frame) / 30)
        }
        assert(expressions.isEmpty && prompts == 0)
        interaction.speech.utter("너 정말 귀여워", id: 1)
        try await Task.sleep(for: .milliseconds(80))
        assert(expressions == [.emotion(.happy)] && prompts == 1, "Speech alone must reach the actual presentation callback")
        interaction.stop()

        speechEmotion = .greeting
        await start()
        interaction.speech.utter("안녕 반가워", id: 2)
        try await Task.sleep(for: .milliseconds(80))
        assert(expressions.last == .emotion(.greeting), "Greeting speech must not require a wave")
        interaction.stop()

        for listening in [false, true] {
            let localBrain = EmotionIntelligenceController(infer: { _ in
                prompts += 1
                return .happy
            }, unavailableReason: { "offline" }, usesHandContext: false, usesListeningReactions: listening)
            let localInteraction = GreetingInteractionController(intelligence: localBrain)
            for (index, word) in ["안녕", "안녕하세요", "하이", "바이바이", "바이 바이", "안녕 반가워!", "반가워", "헬로", "양파카 반가워!", "양파카 헬로!"].enumerated() {
                var greetings = 0
                await localInteraction.start(onGreeting: { greetings += 1 })
                let beforeGreeting = prompts
                let id = UInt64(100 + index)
                localInteraction.speech.preview(word, id: id)
                assert(greetings == 1, "Raw partial greeting must react synchronously before utterance debounce")
                localInteraction.speech.utter(word, id: id, isFinal: false)
                localInteraction.speech.utter(word, id: id)
                try await Task.sleep(for: .milliseconds(80))
                assert(greetings == 1 && prompts == beforeGreeting,
                       "Partial/final callbacks must neither replay greeting nor call Gemini")
                localInteraction.stop()
            }
        }
        for text in ["하이킹 갔어", "안녕히 가세요", "바이올린", "안녕하세요라고 했어", "반가워서 웃었어", "헬로키티"] {
            assert(!SpeechPhrasePolicy.isImmediateGreeting(text))
        }

        await start()
        let beforeOffer = expressions.count
        let offerTime = ProcessInfo.processInfo.systemUptime
        for frame in 0...50 {
            interaction.receiveFist(.init(center: .init(x: 0.5, y: 0.5), area: 0.05, isOfferhand: true),
                                    at: offerTime + Double(frame) / 10)
        }
        assert(expressions.count == beforeOffer,
               "A visible palm must never request Offerhand without speech")
        interaction.stop()

        // A confirmed forceful fist swing triggers Angry.
        await start()
        let before = expressions.count
        let strike = ProcessInfo.processInfo.systemUptime
        for frame in 0 ... 2 {
            interaction.receiveFist(.init(center: CGPoint(x: 0.2 + Double(frame) * 0.18, y: 0.5),
                                           area: 0.01, isFist: true, palmArea: 0.01),
                                    at: strike + Double(frame) / 15)
        }
        assert(expressions.count == before + 1 && expressions.last == .emotion(.angry))
        interaction.speech.utter("너 정말 귀여워", id: 3)
        try await Task.sleep(for: .milliseconds(80))
        assert(expressions.count == before + 1, "An immediate fist reaction must retain its short protection")
        interaction.resetHand()
        interaction.stop()

        // Camera reset must not revoke an independent speech result.
        speechEmotion = .surprised
        await start()
        interaction.speech.utter("깜짝 놀랐어", id: 4)
        interaction.resetHand()
        try await Task.sleep(for: .milliseconds(80))
        assert(expressions.last == .emotion(.surprised))
        interaction.stop()

        // Only committed spoken requests trigger Offerhand.
        for command in ["손", "손!", "손 줘", "손 주세요", "손 내밀어 줘"] {
            assert(SpeechPhrasePolicy.isOfferhandRequest(command))
        }
        for phrase in ["손님", "손이 아파", "손 하지 마", "손 줬어", "친구가 손 내밀었어"] {
            assert(!SpeechPhrasePolicy.isOfferhandRequest(phrase))
        }
        await start()
        let beforeHandSpeech = expressions.count
        let promptsBeforeHandSpeech = prompts
        interaction.speech.preview("손", id: 500)
        interaction.speech.utter("손", id: 500, isFinal: false)
        assert(expressions.count == beforeHandSpeech, "A partial 손 may still become 손님")
        interaction.speech.utter("손", id: 500)
        assert(expressions.count == beforeHandSpeech + 1 && expressions.last == .action(.offerHand))
        assert(prompts == promptsBeforeHandSpeech, "Hand command must run locally without inference")
        try await Task.sleep(for: .milliseconds(2800))
        interaction.speech.utter("손", id: 500)
        assert(expressions.count == beforeHandSpeech + 1, "The same utterance must not replay")
        interaction.speech.utter("손", id: 501)
        assert(expressions.count == beforeHandSpeech + 2 && expressions.last == .action(.offerHand),
               "A new spoken hand command must work again after the reaction")
        assert(prompts == promptsBeforeHandSpeech)
        interaction.stop()

        // Wink is a silent local gesture, deduplicated across partial/final speech.
        assert(SpeechPhrasePolicy.isWinkRequest("윙크!"))
        assert(SpeechPhrasePolicy.isWinkRequest("윙크 해 줘"))
        assert(!SpeechPhrasePolicy.isWinkRequest("윙크하지 마"))
        assert(!SpeechPhrasePolicy.isWinkRequest("친구가 윙크했어"))
        assert(SpeechPhrasePolicy.winkRequestCount("윙크 윙크 해 줘!") == 2)
        assert(SpeechPhrasePolicy.winkRequestCount("윙크 해줘요 윙크해봐") == 2)
        assert(SpeechPhrasePolicy.winkRequestCount("윙크 윙크하지 마") == 0)
        assert(SpeechPhrasePolicy.winkRequestCount("윙크했어 윙크") == 0)
        let eyes = EmotionPresentationController()
        eyes.start()
        eyes.setSpeechActive(true)
        var winks = 0
        let beforeWink = prompts
        await interaction.start(onGreeting: {}, onWink: { winks += 1; eyes.presentWink() })
        interaction.speech.utter("윙크", id: 10, isFinal: false)
        interaction.speech.utter("윙크", id: 10)
        try await Task.sleep(for: .milliseconds(60))
        assert(winks == 1 && prompts == beforeWink && eyes.winkProgress == 1)
        assert(eyes.soundCueID == 0 && eyes.speechIsActive)
        try await Task.sleep(for: .milliseconds(400))
        assert(eyes.winkProgress == 0)

        // Recognition can append repeated requests before the 800-ms commit.
        // Revisions and final delivery must not replay the same occurrence.
        interaction.speech.utter("윙크 윙크", id: 10, isFinal: false)
        try await Task.sleep(for: .milliseconds(60))
        assert(winks == 2 && eyes.winkProgress == 1)
        interaction.speech.utter("윙크 윙크 해줘", id: 10, isFinal: false)
        interaction.speech.utter("윙크 윙크 해줘", id: 10)
        assert(winks == 2)
        // A third command arriving during the second gesture waits its turn.
        interaction.speech.utter("윙크 윙크 해줘 윙크", id: 10, isFinal: false)
        interaction.speech.utter("윙크 윙크 해줘 윙크", id: 10)
        assert(winks == 3)
        try await Task.sleep(for: .milliseconds(400))
        assert(eyes.winkProgress == 1, "An in-flight wink must retain the next request")
        try await Task.sleep(for: .milliseconds(400))
        assert(eyes.winkProgress == 0 && prompts == beforeWink)
        interaction.speech.utter("윙크 해 줘", id: 11)
        try await Task.sleep(for: .milliseconds(60))
        assert(winks == 4 && eyes.winkProgress == 1)
        interaction.speech.utter("윙크 해 줘 윙크", id: 11)
        interaction.stop(); eyes.stop()
        try await Task.sleep(for: .milliseconds(450))
        assert(eyes.winkProgress == 0 && prompts == beforeWink)

        // A recognized request must survive a closed expression, rather than
        // updating the speech status and silently dropping the gesture.
        eyes.start()
        eyes.presentEmotion(.closedUp)
        try await Task.sleep(for: .milliseconds(300))
        assert(eyes.displayedEmotion == .closedUp)
        let cuesBeforeQueuedWink = eyes.soundCueID
        await interaction.start(onGreeting: {}, onWink: { eyes.presentWink() })
        interaction.speech.utter("윙크", id: 12)
        var sawQueuedWink = false
        for _ in 0 ..< 160 {
            if eyes.winkProgress == 1 {
                sawQueuedWink = true
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        assert(sawQueuedWink, "A wink requested during a closed expression must run after reopening")
        assert(eyes.displayedEmotion == .idle && eyes.blinkProgress == 0)
        assert(eyes.soundCueID == cuesBeforeQueuedWink + 1,
               "Only the existing neutral return may emit a cue; wink must stay silent")
        interaction.stop(); eyes.stop()

        // A request arriving while entry is closing must also survive the
        // transition committing a closed expression after the request.
        eyes.start()
        eyes.presentEmotion(.closedDownFast)
        eyes.presentWink()
        sawQueuedWink = false
        for _ in 0 ..< 160 {
            if eyes.winkProgress == 1 {
                sawQueuedWink = true
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        assert(sawQueuedWink, "A closing transition must not consume a queued wink")
        eyes.stop()

        // Stopping while a wink is queued must not replay it on the next start.
        eyes.start()
        eyes.presentEmotion(.closedUp)
        try await Task.sleep(for: .milliseconds(300))
        eyes.presentWink()
        eyes.stop()
        eyes.start()
        try await Task.sleep(for: .milliseconds(500))
        assert(eyes.winkProgress == 0)
        eyes.stop()
        print("PASS: speech-only routing, local silent wink with partial/final deduplication and lifecycle cancellation, fist protection, and camera resets")
    }

    @MainActor private static func checkSeedEvents() async throws {
        var events: [SeedEvent] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil },
            usesHandContext: false, usesListeningReactions: true,
            inferListening: { prompt in
                let context = try EmotionContext.decode(prompt)
                return ListeningDecision(scope: .story, intent: context.utterance.contains("슬펐") ? .concern : .celebrate,
                    intensity: 0.8, confidence: 1,
                    petEmotion: context.utterance.contains("슬펐") ? "disappointed" : "happy", summary: "",
                    evidence: context.utterance)
            }, usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        let interaction = GreetingInteractionController(intelligence: brain)
        await interaction.start(onGreeting: {}, onSeed: { events.append($0) })
        interaction.speech.utter("손", id: 1, isFinal: false)
        precondition(events.isEmpty, "partial speech must not award seeds")
        interaction.speech.utter("손", id: 1)
        interaction.speech.utter("나 오늘 커피 마셨는데 맛있었어", id: 2)
        for _ in 0..<200 {
            if events.contains(where: { $0.source == .story }) { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        interaction.speech.utter("손", id: 3)
        interaction.speech.utter("나 오늘 슬펐어", id: 4)
        for _ in 0..<200 {
            if events.contains(where: { $0.emotion == .disappointed }) { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let unique = Dictionary(events.map { ($0.eventID, $0) }, uniquingKeysWith: { first, _ in first })
        if unique.count != 4 {
            let labels = events.map { $0.source.rawValue + "/" + $0.emotion.modelName }
            let diagnostic = "Seed events: \(labels) · brain: \(brain.status)\n"
            FileHandle.standardError.write(Data(diagnostic.utf8))
        }
        precondition(unique.count == 4, "two separate hand requests and two final story judgments must each award")
        precondition(unique.values.filter { $0.snack == .carrot }.count == 2)
        precondition(unique.values.filter { $0.snack == .onion }.count == 1)
        precondition(unique.values.filter { $0.snack == .hay }.count == 1)
        precondition(unique.values.first { $0.snack == .onion }?.utterance == "나 오늘 커피 마셨는데 맛있었어")
        precondition(unique.values.first { $0.snack == .hay }?.utterance == "나 오늘 슬펐어")
        interaction.speech.utter("손", id: 3)
        precondition(Set(events.map(\.eventID)).count == 4, "repeated final callbacks must reuse event IDs")
        interaction.stop()
        print("PASS: production routing emits hand/positive/hand/negative seed events, independently of motion cooldown")
    }

    @MainActor private static func checkGuidedSpeechIsolation() async {
        let interaction = GreetingInteractionController()
        var wishTurns = 0
        var tutorialTurns = 0
        await interaction.start(onGreeting: {}, consumeWishSpeech: { _, _, _ in
            wishTurns += 1
            return true
        }, consumeTutorialSpeech: { _, _, _ in
            tutorialTurns += 1
            return true
        })
        interaction.speech.preview("손", id: 1)
        interaction.speech.utter("손", id: 1)
        precondition(wishTurns > 0 && tutorialTurns == 0,
                     "Wish speech must not advance the onboarding handler")
        interaction.stop()
        wishTurns = 0
        await interaction.start(onGreeting: {}, consumeTutorialSpeech: { _, _, _ in
            tutorialTurns += 1
            return true
        })
        interaction.speech.utter("안녕", id: 2)
        precondition(wishTurns == 0 && tutorialTurns > 0,
                     "A fresh onboarding session must not retain the wishlist handler")
        interaction.stop()
    }

    @MainActor private static func checkImmediateNameGuidance() async {
        let interaction = GreetingInteractionController()
        var names: [String] = []
        var genericEmotions = 0
        var guidedTurns = 0
        var allowsNames = true
        await interaction.start(onGreeting: {}, onEmotion: { _ in genericEmotions += 1 },
            canReactToName: { allowsNames }, onNameCall: { text, _ in names.append(text) },
            consumeWishSpeech: { _, _, _ in guidedTurns += 1; return true },
            consumeTutorialSpeech: { _, _, _ in guidedTurns += 1; return true })
        interaction.speech.preview("양파", id: 1)
        precondition(names == ["양파"] && guidedTurns == 0 && genericEmotions == 0,
                     "Names must reach their dedicated immediate callback before either guide")
        interaction.speech.preview("양파카", id: 1)
        interaction.speech.utter("양파카야", id: 1)
        precondition(names.count == 1, "A longer revision and final result must not replay a call")
        interaction.speech.preview("양파파", id: 2)
        precondition(names.count == 2, "A new physical call must react again")
        allowsNames = false
        interaction.speech.preview("양파카", id: 3)
        precondition(names.count == 2 && guidedTurns > 0,
                     "Earlier onboarding steps retain control of their own progression")
        allowsNames = true
        interaction.speech.preview("양파카", id: 3)
        precondition(names.count == 3, "A disabled guide must not consume the name detector's ID")
        interaction.stop()
    }

    @MainActor private static func checkNameCalls() async throws {
        var aliasOutput: [Emotion] = []
        let aliasInteraction = GreetingInteractionController(petName: { "양파카" })
        await aliasInteraction.start(onGreeting: {}, onEmotion: { aliasOutput.append($0) })
        aliasInteraction.speech.preview("양파", id: 80)
        precondition(aliasOutput == [.happy], "The two-syllable prefix must react before completion")
        aliasInteraction.speech.preview("양파카", id: 80)
        aliasInteraction.speech.utter("얌파까야", id: 80, isFinal: false)
        precondition(aliasOutput == [.happy], "Similar-name partial results react immediately")
        aliasInteraction.speech.utter("얌파까야", id: 80)
        aliasInteraction.speech.utter("얌파까야", id: 80)
        precondition(aliasOutput == [.happy], "Similar calls reach Happy once per utterance")
        aliasInteraction.speech.preview("양파파", id: 81)
        precondition(aliasOutput == [.happy, .happy], "Yangpapa must immediately reach the expression callback")
        aliasInteraction.stop()

        let suite = "oso-name-checks-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        precondition(AppPreferences.petName(defaults: defaults) == "양파카")
        defaults.set("  ", forKey: AppPreferences.yampacaNameKey)
        precondition(AppPreferences.petName(defaults: defaults) == "양파카")
        precondition(PetNameRule.isCall("양파카야!", name: "양파카"))
        for call in ["양파", "양파파", "양파파야", "양 파 파", "양 파", "양파야!", "양파까", "얌파카야", "양파가", "양파커", "양파캐야", "양파코", "양바카", "양빠카",
                     "양박카", "알파카야", "얀파카", "앙파카", "영파카", "양 파 까", "저기 얌파카야아~",
                     "양파까! 양파카야!", "양파카요"] {
            precondition(PetNameRule.isCall(call, name: "양파카"), "Similar name call: \(call)")
            precondition(OnboardingNameCallRule.isCall(call), "Tutorial uses the same aliases")
            precondition(!PetNameRule.isCall(call, name: "초코"), "Aliases do not override a renamed pet")
        }
        for story in ["양", "양파가 맛있어", "알파카를 봤어", "양파값", "양파카는 귀여워", "양파카야 오늘 뭐 해"] {
            precondition(!PetNameRule.isCall(story, name: "양파카"), "Do not turn narration into a call")
        }
        precondition(PetNameRule.isCall("콩아", name: "콩"))
        precondition(PetNameRule.isCall("MOCHI!", name: "Mochi"))
        precondition(!PetNameRule.isCall("초코우유", name: "초코"))
        precondition(!PetNameRule.isCall("왕양파카", name: "양파카"))
        precondition(PetNameRule.isCall(" 양파카 ", name: "양파카"))
        precondition(!PetNameRule.isCall("양파카 내가 오늘 무슨 일이 있었냐면", name: "양파카"))
        precondition(!PetNameRule.isCall("양파카야 안녕", name: "양파카"))
        precondition(!PetNameRule.isCall("아무 말", name: ".*"))

        var storyOutput: [Emotion] = []
        let storyInteraction = GreetingInteractionController(petName: { "양파카" })
        await storyInteraction.start(onGreeting: {}, onEmotion: { storyOutput.append($0) })
        for (index, story) in ["양", "양파가 맛있어", "양파카는 귀여워", "알파카를 봤어"].enumerated() {
            storyInteraction.speech.preview(story, id: UInt64(100 + index))
        }
        precondition(storyOutput.isEmpty, "Eager recognition must still reject non-call transcripts")
        storyInteraction.stop()

        var longOutput: [Emotion] = []
        let longInteraction = GreetingInteractionController(petName: { "양파카" })
        await longInteraction.start(onGreeting: {}, onEmotion: { longOutput.append($0) })
        longInteraction.speech.preview("양파카", id: 90)
        longInteraction.speech.utter("양파카", id: 90, isFinal: false)
        longInteraction.speech.preview("양파카 내가 오늘 무슨 일이 있었냐면", id: 90)
        longInteraction.speech.utter("양파카 내가 오늘 무슨 일이 있었냐면", id: 90)
        precondition(longOutput == [.happy], "A recognized name reacts immediately even if speech later continues")
        longInteraction.stop()

        var output: [Emotion] = []
        var observation = AttachedObservationTranscript()
        let interaction = GreetingInteractionController(
            petName: { AppPreferences.petName(defaults: defaults) })
        await interaction.start(onGreeting: { output.append(.greeting) },
                                onEmotion: { output.append($0) },
                                onDiaryTranscript: { observation.record($0, isFinal: $1, utteranceID: $2) },
                                onSeed: { observation.recordEvent($0) })
        interaction.speech.preview("양파카야", id: 1)
        precondition(output == [.happy], "Transcript changes must react before debounced or final callbacks")
        interaction.speech.utter("양파카야", id: 1, isFinal: false)
        precondition(output == [.happy], "Partial callbacks must not repeat the immediate reaction")
        interaction.speech.utter("양파카야", id: 1)
        precondition(output == [.happy], "name calls take priority and partial/final callbacks react once")
        interaction.speech.utter("양파카", id: 2)
        precondition(output == [.happy, .happy], "a new utterance can call the name again")

        // A saved name is picked up by already-running callbacks, without restarting the coordinator.
        defaults.set("초코", forKey: AppPreferences.yampacaNameKey)
        precondition(AppPreferences.petName(defaults: UserDefaults(suiteName: suite)!) == "초코")
        interaction.speech.utter("양파카", id: 3)
        interaction.speech.utter("초코우유", id: 4)
        precondition(output.count == 2, "old names and longer words must not trigger Happy")
        interaction.speech.preview("초코야", id: 5)
        precondition(output.count == 3, "Saved names also react to the first transcript update")
        interaction.speech.utter("초코야", id: 5)
        precondition(output == [.happy, .happy, .happy], "renamed calls reach production Happy output")
        let draft = observation.draft()
        let nameSummary = ObservationInteractionNarration.summaries(events: draft.events).filter { $0.source == .nameCall }
        precondition(nameSummary.count == 1 && nameSummary[0].emotion == .happy && nameSummary[0].count == 3)
        precondition(draft.utterances.count == 5 && draft.text.contains("초코야"))
        precondition(draft.storyText == "양파카\n초코우유", "Unclassified speech is kept; known name calls are narrated as interactions")
        let diary = ObservationInteractionNarration.paragraphs(events: draft.events, dizzyEvents: [], variation: 0).joined()
        precondition(diary.contains("내 이름을 많이 불러줘서 행복했다"))
        interaction.stop()
        await interaction.start(onGreeting: {}, onEmotion: { output.append($0) })
        interaction.speech.utter("초코", id: 5)
        precondition(output.count == 4, "restarting clears name deduplication")
        interaction.stop()
        print("PASS: default/saved/renamed name calls route to Happy once per utterance")
    }

}
