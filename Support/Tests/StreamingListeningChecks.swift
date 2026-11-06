import Foundation

@MainActor private final class StreamingReasoner {
    var requests: [(String, CheckedContinuation<ListeningDecision, Error>)] = []
    var canceledResponses = 0
    func infer(_ prompt: String) async throws -> ListeningDecision {
        let decision: ListeningDecision = try await withCheckedThrowingContinuation { requests.append((prompt, $0)) }
        if Task.isCancelled { canceledResponses += 1 }
        return decision
    }
    func reply(intent: ListeningIntent = .concern, meaning: ListeningDecision.Meaning = .clear,
               evidence: String, scope: ListeningDecision.Scope = .story, petEmotion: String = "idle") {
        requests.removeFirst().1.resume(returning: .init(scope: scope, intent: intent,
            intensity: 0.9, confidence: 0.99, petEmotion: petEmotion, summary: "발표 중 말을 잊어 창피했음",
            meaning: meaning, evidence: evidence))
    }
}

@main struct StreamingListeningChecks {
    @MainActor static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    @MainActor static func settle(_ milliseconds: Int = 80) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds))
    }

    @MainActor static func main() async throws {
        try await checkAppleCommitsDuringSpeech()
        try await checkStoriesWaitForSpeechEnd()
        checkStableMeaning()
        checkRelevance()
        try await checkCompatibleResponseDuringQueue()
        try await checkImmediateFeelings()
        try await checkNaturalFeelingVariants()
        try await checkFeelingDuringGreeting()
        try await checkContinuousEmotionHandoff()
        try await checkLatestOnlyQueue()
        try await checkCurrentClauseSurvivesSlowQueue()
        try await checkShortEmotionalChange()
        try await checkContinuousSpeech()
        try await checkNewMeaningSupersedesOld()
        try await checkFinalConfirmsMemory()
        try await checkGroundingAndExpiry()
        try await checkDirectInteractionDeferral()
        print("PASS: stable prefixes during continuous speech, normal extensions/resumption preserve empathy, meaning revisions cancel, grounded partial empathy, superseded/expired/unfinished/unfounded responses drop; current slower results remain eligible, direct interactions still wait")
    }

    @MainActor static func checkAppleCommitsDuringSpeech() async throws {
        let reasoner = StreamingReasoner()
        var hardware: [Emotion] = []
        var decisions: [ListeningDecision] = []
        var accepted: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { hardware.append($0) })
        eyes.start(reducesMotion: true)
        eyes.setSpeechActive(true)
        let controller = EmotionIntelligenceController(
            allowsSpeechPreviews: true, usesHandContext: false, usesListeningReactions: true,
            minimumListeningInterval: 0,
            inferListening: { try await reasoner.infer($0) },
            usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        controller.onAcceptedStory = { _, emotion, _ in accepted.append(emotion) }
        controller.start(onEmotion: { _ in }, onListeningReaction: {
            decisions.append($0)
            eyes.presentListeningReaction($0)
        })
        let phrase = "오늘 발표하다가 말을 까먹어서 너무 창피했어"
        controller.receiveSpeech(phrase, at: now, isFinal: false, utteranceID: 700)
        try await settle(260)
        assert(reasoner.requests.count == 1, "Apple mode must judge stable speech before final")
        reasoner.reply(evidence: "너무 창피했어", petEmotion: "disappointed")
        try await settle(2200)
        assert(decisions.first?.utteranceID == 700)
        assert(eyes.listeningEmotion == .disappointed && eyes.listeningReactionWeight == 1)
        assert(hardware == [.disappointed] && eyes.soundCueID == 0, "A grounded mid-speech decision commits the existing hardware emotion after the nod")
        controller.receiveSpeech(phrase, at: now, isFinal: true, utteranceID: 700)
        try await settle()
        assert(reasoner.requests.isEmpty, "Finalizing the same text must not judge or send the emotion twice")
        assert(eyes.listeningReactionWeight == 1, "The committed emotion keeps its full expression")
        assert(hardware == [.disappointed], "Finalization must not duplicate the committed hardware command")
        assert(accepted == [.disappointed], "Finalization must still record the accepted story without another inference")
        eyes.invalidateListeningTranscript()
        assert(eyes.listeningReactionWeight == 0)
        controller.stop()
        eyes.stop()
    }

    @MainActor static func checkStoriesWaitForSpeechEnd() async throws {
        for local in [false, true] {
            let model = StreamingReasoner()
            var reactions: [ListeningDecision] = []
            let brain = EmotionIntelligenceController(
                allowsSpeechPreviews: false, usesHandContext: false,
                minimumListeningInterval: 0, inferListening: model.infer,
                usesLocalFeelingRules: { local }, requiresExactSpeechMatch: true)
            brain.start(onEmotion: { _ in fatalError("A story is not a direct interaction") },
                        onListeningReaction: { reactions.append($0) })
            brain.receiveVoiceActivity(true, utteranceID: 800)
            brain.receiveSpeech("나 슬퍼", at: now, isFinal: false, utteranceID: 800)
            try await settle(250)
            assert(reactions.isEmpty && model.requests.isEmpty, "Partial stories must not trigger local feelings or inference")
            brain.receiveSpeech("나 슬퍼", at: now, isFinal: true, utteranceID: 800)
            try await settle(100)
            assert(reactions.isEmpty && model.requests.isEmpty, "Final text still waits for active speech to stop")
            brain.receiveVoiceActivity(false, utteranceID: 800)
            try await settle(100)
            assert(model.requests.count == 1)
            model.reply(evidence: "나 슬퍼", petEmotion: "disappointed")
            try await settle()
            assert(reactions.count == 1 && reactions[0].storyEmotion == .disappointed)
            brain.stop()
        }
        let model = StreamingReasoner()
        var reactions: [ListeningDecision] = []
        let brain = EmotionIntelligenceController(
            usesHandContext: false, minimumListeningInterval: 0, inferListening: model.infer,
            usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        brain.start(onEmotion: { _ in }, onListeningReaction: { reactions.append($0) })
        brain.receiveSpeech("오늘 발표가 너무 창피했어", at: now, isFinal: true, utteranceID: 801)
        try await settle(100)
        brain.receiveVoiceActivity(true, utteranceID: 801)
        model.reply(evidence: "너무 창피했어", petEmotion: "disappointed")
        try await settle()
        assert(reactions.isEmpty, "A result arriving after speech resumes must be held")
        brain.receiveVoiceActivity(false, utteranceID: 801)
        try await settle()
        assert(reactions.count == 1)
        brain.stop()

        let eyes = EmotionPresentationController()
        eyes.defersListeningReactionsDuringSpeech = true
        eyes.start(reducesMotion: true)
        eyes.setSpeechActive(true)
        eyes.presentListeningReaction(.init(scope: .story, intent: .concern, intensity: 1,
            confidence: 1, petEmotion: "disappointed", summary: "", evidence: "서운했어"))
        assert(eyes.listeningReactionWeight == 0)
        eyes.setSpeechActive(false)
        try await settle(100)
        assert(eyes.listeningReactionWeight == 1)
        eyes.stop()
    }

    static func checkStableMeaning() {
        var flow = ListeningSpeechFlow()
        let prefix = "오늘 발표하다가 말을 까먹었어"
        assert(!flow.observe(prefix, id: 1, at: 0))
        assert(flow.stableCandidate(at: 0.11) == nil)
        assert(flow.stableCandidate(at: 0.13) == prefix)
        flow.anchorSubmitted(prefix)
        assert(!flow.observe(prefix + " 그래서 다음 이야기를", id: 1, at: 0.5))
        assert(!flow.observe(prefix + " 그래서 다른 설명을 이어서", id: 1, at: 0.6),
               "Changing an unanchored tail must preserve the established meaning")
        assert(flow.preserves(prefix, id: 1))
        assert(flow.observe("오늘 발표하다가 말을 안 까먹었어", id: 1, at: 0.7))
        assert(!flow.preserves(prefix, id: 1))
        assert(flow.observe("근데 지금은 괜찮아졌어", id: 2, at: 1))

        for phrase in ["기뻐", "너무 좋았어", "정말 행복했어", "걱정돼", "화나", "설레"] {
            var short = ListeningSpeechFlow()
            _ = short.observe(phrase, id: 1, at: 0)
            assert(short.stableCandidate(at: 0.46) == phrase,
                   "Short feelings must reach semantic inference, not be classified locally")
        }

        var setup = ListeningSpeechFlow()
        _ = setup.observe("오늘 발표를 잘 마쳐서", id: 1, at: 0)
        assert(setup.stableCandidate(at: 0.2) == nil,
               "An unfinished setup must not occupy the network ahead of the feeling clause")
        _ = setup.observe("오늘 발표를 잘 마쳐서 기분이 정말 좋았어", id: 1, at: 0.3)
        assert(setup.stableCandidate(at: 0.5) == "오늘 발표를 잘 마쳐서 기분이 정말 좋았어")
        var continuation = ListeningSpeechFlow()
        _ = continuation.observe("오늘 친구를 만나서 정말 좋았어 같이 밥을 먹어서", id: 1, at: 0)
        assert(continuation.stableCandidate(at: 0.2) == "오늘 친구를 만나서 정말 좋았어",
               "Select the earlier completed meaning instead of appending an unfinished setup")
        assert(SpeechPhrasePolicy.canInterpretDuringSpeech("너무 행복해서"))
        assert(!SpeechPhrasePolicy.canInterpretDuringSpeech("오늘 발표를 마쳐서"))

        var suffix = ListeningSpeechFlow()
        _ = suffix.observe("오늘 너무 창피했어", id: 1, at: 0)
        _ = suffix.observe("오늘 너무 창피했어서", id: 1, at: 0.4)
        assert(suffix.stableCandidate(at: 0.5) == nil,
               "An older stable prefix ending halfway through the current word is not a meaning candidate")
    }

    static func checkRelevance() {
        let original = "오늘 친구를 만나서 정말 좋았어"
        assert(StoryResponseRelevance.allows(original: original, latest: original + " 같이 산책해서 좋았어", emotion: .happy))
        assert(StoryResponseRelevance.allows(original: original, latest: original + " 같이 집에 돌아왔어", emotion: .happy))
        for tail in [" 그런데 사실은 슬펐어", " 지금은 걱정돼", " 화가 났어", " 좋았던 게 아니야", " 안 행복해", " 힘들었어", " 친구는 슬프다고 했어"] {
            assert(!StoryResponseRelevance.allows(original: original, latest: original + tail, emotion: .happy),
                   "A contradictory or revised clause must not receive an old happy expression")
        }
        assert(!StoryResponseRelevance.allows(original: original, latest: "다른 얘기를 할게", emotion: .happy))
        assert(!StoryResponseRelevance.allows(original: "속상했어", latest: "속상했어 이제 괜찮아졌어", emotion: .disappointed))
    }

    @MainActor static func checkCompatibleResponseDuringQueue() async throws {
        let model = StreamingReasoner()
        var reactions: [ListeningIntent] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { reactions.append($0.intent) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let original = "오늘 친구를 만나서 정말 좋았어"
        _ = brain.observeListeningTranscript(original, utteranceID: 1, at: now)
        try await settle(220)
        assert(model.requests.count == 1)
        _ = brain.observeListeningTranscript(original + " 같이 산책해서 좋았어", utteranceID: 1, at: now)
        try await settle(220)
        model.reply(intent: .celebrate, evidence: "정말 좋았어", petEmotion: "happy")
        try await settle()
        assert(reactions == [.celebrate] && model.requests.count == 1,
               "Compatible queued words must not hide the first grounded response")
        model.reply(intent: .celebrate, evidence: "좋았어", petEmotion: "happy")
        try await settle()
        brain.stop()
    }

    @MainActor static func checkImmediateFeelings() async throws {
        assert(ImmediateFeelingRule.emotion(in: "정말 행복해") == .happy)
        assert(ImmediateFeelingRule.emotion(in: "나 지금 너무 화나") == .angry)
        assert(ImmediateFeelingRule.emotion(in: "내일 기대돼") == nil,
               "Longer/contextual phrases remain model decisions")
        for text in ["행복하지 않아", "안 행복해", "행복해?", "친구가 행복해", "행복해라고 했어", "행복해 보이지만 사실은 아니야",
                     "친구가 너무 창피했어", "친구가 지금은 괜찮아졌어", "너무 창피했어?",
                     "너무 창피하지 않았어", "지금은 괜찮아지지 않았어", "친구가 '괜찮아졌어'라고 했어"] {
            assert(ImmediateFeelingRule.emotion(in: text) == nil)
        }
        assert(ImmediateFeelingRule.feeling(in: "오늘 발표하다가 말을 까먹었어 너무 창피했어")?.evidence == "너무 창피했어")
        assert(ImmediateFeelingRule.emotion(in: "근데 친구들이 잘했다고 해줘서 지금은 괜찮아졌어") == .happy)
        let model = StreamingReasoner()
        let eyes = EmotionPresentationController()
        var reactions = 0
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        eyes.start(); eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: {
            reactions += 1
            eyes.presentListeningReaction($0)
        })
        _ = brain.observeListeningTranscript("정말 행복해", utteranceID: 1, at: now)
        try await settle(2400)
        assert(model.requests.count == 1 && reactions == 1 && eyes.listeningEmotion == .happy,
               "Explicit happiness must appear before the network reply")
        model.reply(intent: .celebrate, evidence: "행복해", petEmotion: "happy")
        try await settle()
        assert(reactions == 1, "AI confirmation must not replay an identical local expression")
        assert(brain.observeListeningTranscript("정말 행복하지 않아", utteranceID: 1, at: now))
        eyes.invalidateListeningTranscript()
        assert(eyes.listeningReactionWeight == 0)
        brain.stop(); eyes.stop()
    }

    @MainActor static func checkNaturalFeelingVariants() async throws {
        for text in ["너무 창피했어요?", "너무 창피하지 않았어요", "친구가, 너무 창피했어요",
                     "친구는요 너무 창피했어요", "지금은 좀 괜찮아지지 않았어요",
                     "친구가 ‘지금은 좀 괜찮아졌어요’라고 했어요"] {
            assert(ImmediateFeelingRule.feeling(in: text) == nil, "Do not relax subject/negation/quotation checks: \(text)")
        }
        let variants: [(String, Emotion)] = [
            ("오늘 발표하다가 말을 까먹었어, 너무 창피했어", .disappointed),
            ("오늘 발표하다가 말을 까먹었어요，너무 창피했어요", .disappointed),
            ("너무 창피했어요", .disappointed),
            ("근데 친구들이 잘했다고 해줘서 지금은 좀 괜찮아졌어", .happy),
            ("지금은 좀 괜찮아졌어요", .happy)
        ]
        for (text, expected) in variants {
            let eyes = EmotionPresentationController()
            let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
                inferListening: { _ in throw URLError(.notConnectedToInternet) })
            eyes.start(reducesMotion: true)
            eyes.setSpeechActive(true)
            brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { eyes.presentListeningReaction($0) })
            _ = brain.observeListeningTranscript(text, utteranceID: 1, at: now)
            try await settle(2400)
            assert(eyes.listeningEmotion == expected && eyes.listeningReactionWeight == 1,
                   "Natural transcription variants must react locally even with failed network inference: \(text)")
            brain.stop(); eyes.stop()
        }
    }

    @MainActor static func checkFeelingDuringGreeting() async throws {
        let model = StreamingReasoner()
        let eyes = EmotionPresentationController()
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            inferListening: model.infer)
        eyes.start(reducesMotion: true)
        eyes.presentEmotion(.greeting)
        try await settle(220)
        assert(eyes.displayedEmotion == .greeting)
        eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { eyes.presentListeningReaction($0) })
        let text = "오늘 발표하다가 말을 까먹었어, 너무 창피했어요"
        eyes.observeListeningTranscript(text, isFinal: false)
        _ = brain.observeListeningTranscript(text, utteranceID: 1, at: now)
        try await settle(250)
        assert(eyes.listeningReactionWeight == 0 && eyes.listeningReactionStatus.contains("표시 대기"))
        try await settle(4800)
        assert(eyes.listeningEmotion == .disappointed && eyes.listeningReactionWeight == 1,
               "The first local feeling must appear after greeting without a second transcript or API response")
        brain.stop(); eyes.stop()
        while !model.requests.isEmpty { model.reply(evidence: "너무 창피했어요") }
        try await settle()
    }

    @MainActor static func checkContinuousEmotionHandoff() async throws {
        let model = StreamingReasoner()
        let eyes = EmotionPresentationController()
        var reactions: [ListeningDecision] = []
        // Use production call spacing and keep acoustic speech active throughout.
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            inferListening: model.infer)
        eyes.start(reducesMotion: true)
        eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError("Stories must not interrupt speech with a vocal cue") },
            onListeningReaction: { reactions.append($0); eyes.presentListeningReaction($0) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let event = "오늘 발표하다가 말을 까먹었어"
        _ = brain.observeListeningTranscript(event, utteranceID: 1, at: now)
        try await settle(220)
        assert(model.requests.count == 1)
        let embarrassed = event + " 너무 창피했어"
        _ = brain.observeListeningTranscript(embarrassed, utteranceID: 1, at: now)
        try await settle(220)
        assert(reactions.map(\.storyEmotion) == [.disappointed])
        assert(reactions[0].evidence == "너무 창피했어" && reactions[0].timing?.requestID == 0)
        try await settle(3300)
        assert(eyes.listeningReactionWeight == 1, "Empathy must survive the old 1.2-second cue timeout during continued speech")

        func observe(_ text: String) {
            if brain.observeListeningTranscript(text, utteranceID: 1, at: now) {
                eyes.invalidateListeningTranscript()
            }
        }
        observe(embarrassed + " 근데")
        assert(eyes.listeningEmotion == .disappointed && eyes.listeningReactionWeight == 1,
               "A contrast marker cancels obsolete inference, not already visible empathy")
        model.reply(evidence: "말을 까먹었어")
        try await settle(220)
        assert(model.requests.isEmpty, "A transition must not re-submit the old stable prefix")
        let setup = embarrassed + " 근데 친구들이 잘했다고 해줘서"
        observe(setup)
        try await settle(220)
        assert(model.requests.isEmpty, "Wait for a new feeling rather than replaying the old clause")
        observe(setup + " 지금은")
        try await settle(220)
        assert(model.requests.isEmpty && eyes.listeningReactionWeight == 1)
        let relieved = setup + " 지금은 괜찮아졌어"
        observe(relieved)
        try await settle(220)
        assert(model.requests.count == 1 && reactions.map(\.storyEmotion) == [.disappointed, .happy])
        assert(eyes.listeningEmotion == .happy && eyes.listeningReactionWeight == 1)
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        assert(input["utterance"] as? String == relieved)
        assert(input["latestSegment"] as? String == "괜찮아졌어",
               "AI should focus on the new feeling while retaining the complete story as context")
        model.reply(intent: .celebrate, evidence: "괜찮아졌어", petEmotion: "happy")
        try await settle()
        assert(reactions.count == 2, "AI confirmation must not replay either local expression")
        assert(eyes.soundCueID == 0 && eyes.speechIsActive)
        observe(setup + " 지금은 괜찮아진 게 아니야")
        assert(eyes.listeningReactionWeight == 0, "An actual correction must remove unsupported empathy")
        brain.stop(); eyes.stop()
        while !model.requests.isEmpty { model.reply(evidence: "말을 까먹었어") }
        try await settle()
    }

    @MainActor static func checkLatestOnlyQueue() async throws {
        let model = StreamingReasoner()
        var reactions: [ListeningIntent] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { reactions.append($0.intent) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let first = "오늘 발표가 잘 안 돼서 속상했어"
        _ = brain.observeListeningTranscript(first, utteranceID: 1, at: now)
        try await settle(350)
        assert(model.requests.count == 1, "A stable clause must be submitted during continuous speech within 350ms")
        for tail in [" 친구를 만나서 좋았어", " 친구를 만나서 좋았어 정말 행복했어"] {
            _ = brain.observeListeningTranscript(first + tail, utteranceID: 1, at: now)
            try await settle(350)
            assert(model.requests.count == 1, "Only one inference may run while newer clauses coalesce")
        }
        model.reply(evidence: "속상했어")
        try await settle()
        assert(reactions == [.celebrate] && model.canceledResponses == 0,
               "The local new feeling may appear; the obsolete AI result must not add a reaction or cancel normal inference")
        assert(model.requests.count == 1)
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        assert((input["latestSegment"] as? String)?.hasSuffix("정말 행복했어") == true)
        model.reply(intent: .celebrate, evidence: "정말 행복했어")
        try await settle()
        assert(reactions == [.celebrate] && model.requests.isEmpty)
        brain.stop()
    }

    @MainActor static func checkCurrentClauseSurvivesSlowQueue() async throws {
        let model = StreamingReasoner()
        var intents: [ListeningIntent] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { intents.append($0.intent) })
        let first = "오늘 발표가 너무 창피했어"
        _ = brain.observeListeningTranscript(first, utteranceID: 1, at: now)
        try await settle(220)
        let latest = first + " 친구들이 잘했다고 해줘서 마음이 놓였어"
        _ = brain.observeListeningTranscript(latest, utteranceID: 1, at: now)
        try await settle(3200)
        assert(model.requests.count == 1 && intents.isEmpty)
        model.reply(evidence: "너무 창피했어")
        try await settle()
        assert(model.requests.count == 1 && intents.isEmpty,
               "A still-current new clause must reach inference even after waiting more than three seconds")
        model.reply(intent: .celebrate, evidence: "마음이 놓였어", petEmotion: "happy")
        try await settle()
        assert(intents == [.celebrate])
        brain.stop()
    }

    @MainActor static func checkShortEmotionalChange() async throws {
        let model = StreamingReasoner()
        var reactions: [ListeningIntent] = []
        let eyes = EmotionPresentationController()
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        eyes.start()
        eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError("Story must remain a silent listening response") },
                    onListeningReaction: { reactions.append($0.intent); eyes.presentListeningReaction($0) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let first = "오늘 너무 속상했어"
        _ = brain.observeListeningTranscript(first, utteranceID: 1, at: now)
        try await settle(650)
        assert(model.requests.count == 1)
        model.reply(evidence: "속상했어")
        try await settle(2200)
        assert(eyes.listeningIntent == .concern)
        _ = brain.observeListeningTranscript(first + " 정말 행복했어", utteranceID: 1, at: now)
        try await settle(650)
        assert(model.requests.count == 1)
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        assert(input["latestSegment"] as? String == "정말 행복했어")
        assert(input["utterance"] as? String == first + " 정말 행복했어")
        model.reply(intent: .celebrate, evidence: "행복했어")
        try await settle()
        assert(reactions == [.concern, .celebrate])
        assert(eyes.listeningIntent == .celebrate && eyes.listeningReactionWeight > 0,
               "A positive change within three seconds must replace concern")
        assert(eyes.listeningFeedbackTiming.contains("전사→표시") && brain.listeningTimingStatus.contains("판단→응답"))
        brain.stop()
        eyes.stop()
    }

    @MainActor static func checkContinuousSpeech() async throws {
        let model = StreamingReasoner()
        var reactions: [ListeningDecision] = []
        var commands: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { commands.append($0) })
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        eyes.start()
        eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError("Streaming story must not use the full emotion path") },
                    onListeningReaction: { reactions.append($0); eyes.presentListeningReaction($0) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let prefix = "오늘 발표하다가 말을 까먹었어"
        _ = brain.observeListeningTranscript(prefix, utteranceID: 1, at: now)
        for tail in [" 그래서", " 그래서 다음", " 그래서 다음 설명을", " 그래서 다음 설명을 계속", " 그래서 다음 설명을 계속 이어서", " 그래서 다음 설명을 계속 이어서 하는"] {
            try await settle(100)
            assert(!brain.observeListeningTranscript(prefix + tail, utteranceID: 1, at: now))
        }
        assert(model.requests.count == 1, "An established prefix must be processed even without a 250/800-ms whole-transcript pause")
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        assert(input["speechFinal"] as? Bool == false)
        assert((input["utterance"] as! String).hasPrefix(prefix))
        model.reply(evidence: "말을 까먹었어")
        try await settle(2200)
        assert(reactions.count == 1 && eyes.speechIsActive)
        assert(eyes.listeningReactionWeight > 0 && eyes.listeningReactionWeight <= 1)
        assert(commands == [eyes.listeningEmotion!] && eyes.soundCueID == 0,
               "Grounded streaming emotions commit hardware without an emotional sound")
        brain.receiveVoiceActivity(false, utteranceID: 1)
        eyes.setSpeechActive(false)
        brain.receiveVoiceActivity(true, utteranceID: 1)
        eyes.setSpeechActive(true)
        assert(eyes.listeningReactionWeight > 0, "Resuming normal speech does not erase a compatible response")
        if brain.observeListeningTranscript("아니 사실은 말을 까먹은 게 아니야", utteranceID: 1, at: now) {
            eyes.invalidateListeningTranscript()
        }
        assert(eyes.listeningReactionWeight == 0)
        brain.stop()
        eyes.stop()
        while !model.requests.isEmpty { model.reply(evidence: prefix) }
        try await settle()
    }

    @MainActor static func checkGroundingAndExpiry() async throws {
        for scenario in ["unfinished", "ungrounded", "slowCurrent", "expired"] {
            let model = StreamingReasoner()
            var reactions = 0
            let brain = EmotionIntelligenceController(unavailableReason: { nil },
                decisionLifetime: scenario == "expired" ? 0.3 : EmotionTiming.decisionLifetime, usesHandContext: false,
                minimumListeningInterval: 0, inferListening: model.infer)
            brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { _ in reactions += 1 })
            brain.receiveVoiceActivity(true, utteranceID: 1)
            brain.receiveSpeech("발표 중 말을 잊었어", at: now, utteranceID: 1)
            try await settle()
            assert(model.requests.count == 1)
            if scenario == "slowCurrent" { try await settle(3100) }
            if scenario == "expired" { try await settle(350) }
            model.reply(meaning: scenario == "unfinished" ? .unfinished : .clear,
                        evidence: scenario == "ungrounded" ? "존재하지 않는 사건" : "말을 잊었어")
            try await settle()
            assert(reactions == (scenario == "slowCurrent" ? 1 : 0),
                   "Only a grounded, still-current result inside its request deadline may appear: \(scenario)")
            brain.stop()
        }

        let eyes = EmotionPresentationController()
        eyes.start()
        let expired = ListeningDecision(scope: .story, intent: .concern, intensity: 0.5,
            confidence: 0.99, petEmotion: "idle", summary: "", evidence: "창피했어")
        var stale = expired
        stale.validUntil = now - 0.01
        eyes.presentListeningReaction(stale)
        assert(eyes.listeningReactionWeight == 0, "The view must also reject stale deferred cues")
        var current = expired
        current.validUntil = now + 2
        eyes.presentListeningReaction(current)
        var oldNeutral = ListeningDecision(scope: .story, intent: .listen, intensity: 0,
            confidence: 0.99, petEmotion: "idle", summary: "")
        oldNeutral.validUntil = now - 0.01
        eyes.presentListeningReaction(oldNeutral)
        assert(eyes.listeningReactionWeight > 0, "An expired neutral reply must not erase a newer expression")
        eyes.stop()
    }

    @MainActor static func checkNewMeaningSupersedesOld() async throws {
        let model = StreamingReasoner()
        var intents: [ListeningIntent] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { intents.append($0.intent) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        let prefix = "오늘 발표가 너무 창피했어"
        _ = brain.observeListeningTranscript(prefix, utteranceID: 1, at: now)
        try await settle(650)
        assert(model.requests.count == 1)
        assert(!brain.observeListeningTranscript(prefix + " 친구들이 잘했다고 해줘서 괜찮아졌어", utteranceID: 1, at: now))
        try await settle(650)
        model.reply(evidence: "너무 창피했어")
        try await settle()
        assert(intents == [.celebrate] && model.requests.count == 1,
               "Local relief replaces the earlier snapshot even without an explicit correction marker; old AI empathy must not replay")
        model.reply(intent: .celebrate, evidence: "괜찮아졌어")
        try await settle()
        assert(intents == [.celebrate])
        brain.stop()
    }

    @MainActor static func checkFinalConfirmsMemory() async throws {
        let model = StreamingReasoner()
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() })
        let phrase = "오늘 발표가 너무 창피했어"
        brain.receiveSpeech(phrase, at: now, isFinal: false, utteranceID: 1)
        try await settle(650)
        model.reply(evidence: "너무 창피했어")
        try await settle()
        brain.receiveSpeech(phrase, at: now, utteranceID: 1)
        try await settle()
        assert(model.requests.isEmpty, "Finalizing the committed emotion must not duplicate inference")
        brain.receiveSpeech("다음 이야기를 할게", at: now, utteranceID: 2)
        try await settle()
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        let memory = input["storyContext"] as! [String: Any]
        assert(memory["summary"] as? String == "발표 중 말을 잊어 창피했음")
        brain.stop()
        model.reply(evidence: "다음 이야기를 할게")
        try await settle()
    }

    @MainActor static func checkDirectInteractionDeferral() async throws {
        let model = StreamingReasoner()
        var direct: [Emotion] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { direct.append($0) })
        brain.receiveVoiceActivity(true, utteranceID: 1)
        brain.receiveSpeech("양파카야 정말 귀여워", at: now, isFinal: false, utteranceID: 1)
        try await settle(650)
        assert(model.requests.count == 1)
        model.reply(intent: .listen, evidence: "정말 귀여워", scope: .petInteraction, petEmotion: "happy")
        try await settle()
        assert(direct.isEmpty)
        brain.receiveSpeech("양파카야 정말 귀여워", at: now, utteranceID: 1)
        assert(direct.isEmpty)
        brain.receiveVoiceActivity(false, utteranceID: 1)
        assert(direct == [.happy])
        brain.stop()
    }
}
