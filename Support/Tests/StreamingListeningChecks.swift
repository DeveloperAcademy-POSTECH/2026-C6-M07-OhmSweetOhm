import Foundation

@MainActor private final class StreamingReasoner {
    var requests: [(String, CheckedContinuation<OSOListeningDecision, Error>)] = []
    var canceledResponses = 0
    func infer(_ prompt: String) async throws -> OSOListeningDecision {
        let decision: OSOListeningDecision = try await withCheckedThrowingContinuation { requests.append((prompt, $0)) }
        if Task.isCancelled { canceledResponses += 1 }
        return decision
    }
    func reply(intent: OSOListeningIntent = .concern, meaning: OSOListeningDecision.Meaning = .clear,
               evidence: String, scope: OSOListeningDecision.Scope = .story, petEmotion: String = "idle") {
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
        checkStableMeaning()
        checkRelevance()
        try await checkCompatibleResponseDuringQueue()
        try await checkImmediateFeelings()
        try await checkLatestOnlyQueue()
        try await checkShortEmotionalChange()
        try await checkContinuousSpeech()
        try await checkNewMeaningSupersedesOld()
        try await checkFinalConfirmsMemory()
        try await checkGroundingAndExpiry()
        try await checkDirectInteractionDeferral()
        print("PASS: stable prefixes during continuous speech, normal extensions/resumption preserve empathy, meaning revisions cancel, grounded partial empathy, late/unfinished/unfounded responses drop, direct interactions still wait")
    }

    static func checkStableMeaning() {
        var flow = OSOListeningSpeechFlow()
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
            var short = OSOListeningSpeechFlow()
            _ = short.observe(phrase, id: 1, at: 0)
            assert(short.stableCandidate(at: 0.46) == phrase,
                   "Short feelings must reach semantic inference, not be classified locally")
        }

        var setup = OSOListeningSpeechFlow()
        _ = setup.observe("오늘 발표를 잘 마쳐서", id: 1, at: 0)
        assert(setup.stableCandidate(at: 0.2) == nil,
               "An unfinished setup must not occupy the network ahead of the feeling clause")
        _ = setup.observe("오늘 발표를 잘 마쳐서 기분이 정말 좋았어", id: 1, at: 0.3)
        assert(setup.stableCandidate(at: 0.5) == "오늘 발표를 잘 마쳐서 기분이 정말 좋았어")
        var continuation = OSOListeningSpeechFlow()
        _ = continuation.observe("오늘 친구를 만나서 정말 좋았어 같이 밥을 먹어서", id: 1, at: 0)
        assert(continuation.stableCandidate(at: 0.2) == "오늘 친구를 만나서 정말 좋았어",
               "Select the earlier completed meaning instead of appending an unfinished setup")
        assert(OSOSpeechPhrasePolicy.canInterpretDuringSpeech("너무 행복해서"))
        assert(!OSOSpeechPhrasePolicy.canInterpretDuringSpeech("오늘 발표를 마쳐서"))

        var suffix = OSOListeningSpeechFlow()
        _ = suffix.observe("오늘 너무 창피했어", id: 1, at: 0)
        _ = suffix.observe("오늘 너무 창피했어서", id: 1, at: 0.4)
        assert(suffix.stableCandidate(at: 0.5) == nil,
               "An older stable prefix ending halfway through the current word is not a meaning candidate")
    }

    static func checkRelevance() {
        let original = "오늘 친구를 만나서 정말 좋았어"
        assert(OSOStoryResponseRelevance.allows(original: original, latest: original + " 같이 산책해서 좋았어", emotion: .happy))
        assert(OSOStoryResponseRelevance.allows(original: original, latest: original + " 같이 집에 돌아왔어", emotion: .happy))
        for tail in [" 그런데 사실은 슬펐어", " 지금은 걱정돼", " 화가 났어", " 좋았던 게 아니야", " 안 행복해", " 힘들었어", " 친구는 슬프다고 했어"] {
            assert(!OSOStoryResponseRelevance.allows(original: original, latest: original + tail, emotion: .happy),
                   "A contradictory or revised clause must not receive an old happy expression")
        }
        assert(!OSOStoryResponseRelevance.allows(original: original, latest: "다른 얘기를 할게", emotion: .happy))
        assert(!OSOStoryResponseRelevance.allows(original: "속상했어", latest: "속상했어 이제 괜찮아졌어", emotion: .disappointed))
    }

    @MainActor static func checkCompatibleResponseDuringQueue() async throws {
        let model = StreamingReasoner()
        var reactions: [OSOListeningIntent] = []
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
        assert(OSOImmediateFeelingRule.emotion(in: "정말 행복해") == .happy)
        assert(OSOImmediateFeelingRule.emotion(in: "나 지금 너무 화나") == .angry)
        assert(OSOImmediateFeelingRule.emotion(in: "내일 기대돼") == nil,
               "Longer/contextual phrases remain model decisions")
        for text in ["행복하지 않아", "안 행복해", "행복해?", "친구가 행복해", "행복해라고 했어", "행복해 보이지만 사실은 아니야"] {
            assert(OSOImmediateFeelingRule.emotion(in: text) == nil)
        }
        let model = StreamingReasoner()
        let eyes = OSOEmotionPresentationController()
        var reactions = 0
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        eyes.start(); eyes.setSpeechActive(true)
        brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: {
            reactions += 1
            eyes.presentListeningReaction($0)
        })
        _ = brain.observeListeningTranscript("정말 행복해", utteranceID: 1, at: now)
        try await settle(350)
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

    @MainActor static func checkLatestOnlyQueue() async throws {
        let model = StreamingReasoner()
        var reactions: [OSOListeningIntent] = []
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
        assert(reactions.isEmpty && model.canceledResponses == 0,
               "A normal extension must not cancel the running request or display its obsolete result")
        assert(model.requests.count == 1)
        let input = try JSONSerialization.jsonObject(with: Data(model.requests[0].0.utf8)) as! [String: Any]
        assert((input["latestSegment"] as? String)?.hasSuffix("정말 행복했어") == true)
        model.reply(intent: .celebrate, evidence: "정말 행복했어")
        try await settle()
        assert(reactions == [.celebrate] && model.requests.isEmpty)
        brain.stop()
    }

    @MainActor static func checkShortEmotionalChange() async throws {
        let model = StreamingReasoner()
        var reactions: [OSOListeningIntent] = []
        let eyes = OSOEmotionPresentationController()
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
        try await settle()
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
        var reactions: [OSOListeningDecision] = []
        var commands: [OSOEmotion] = []
        let eyes = OSOEmotionPresentationController(onEmotionRequested: { commands.append($0) })
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
        try await settle()
        assert(reactions.count == 1 && eyes.speechIsActive)
        assert(eyes.listeningReactionWeight > 0 && eyes.listeningReactionWeight <= 1)
        assert(commands.isEmpty && eyes.soundCueID == 0)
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
        for scenario in ["unfinished", "ungrounded", "late"] {
            let model = StreamingReasoner()
            var reactions = 0
            let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
                minimumListeningInterval: 0, inferListening: model.infer)
            brain.start(onEmotion: { _ in fatalError() }, onListeningReaction: { _ in reactions += 1 })
            brain.receiveVoiceActivity(true, utteranceID: 1)
            brain.receiveSpeech("오늘 너무 창피했어", at: now, utteranceID: 1)
            try await settle()
            assert(model.requests.count == 1)
            if scenario == "late" { try await settle(3100) }
            model.reply(meaning: scenario == "unfinished" ? .unfinished : .clear,
                        evidence: scenario == "ungrounded" ? "존재하지 않는 사건" : "너무 창피했어")
            try await settle()
            assert(reactions == 0, "Confidence alone must not authorize \(scenario) feedback")
            brain.stop()
        }

        let eyes = OSOEmotionPresentationController()
        eyes.start()
        let expired = OSOListeningDecision(scope: .story, intent: .concern, intensity: 0.5,
            confidence: 0.99, petEmotion: "idle", summary: "", evidence: "창피했어")
        var stale = expired
        stale.validUntil = now - 0.01
        eyes.presentListeningReaction(stale)
        assert(eyes.listeningReactionWeight == 0, "The view must also reject stale deferred cues")
        eyes.stop()
    }

    @MainActor static func checkNewMeaningSupersedesOld() async throws {
        let model = StreamingReasoner()
        var intents: [OSOListeningIntent] = []
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
        assert(intents.isEmpty && model.requests.count == 1,
               "A newly established clause replaces an earlier snapshot even without an explicit correction marker")
        model.reply(intent: .celebrate, evidence: "괜찮아졌어")
        try await settle()
        assert(intents == [.celebrate])
        brain.stop()
    }

    @MainActor static func checkFinalConfirmsMemory() async throws {
        let model = StreamingReasoner()
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
            minimumListeningInterval: 0, inferListening: model.infer)
        brain.start(onEmotion: { _ in fatalError() })
        let phrase = "오늘 발표가 너무 창피했어"
        brain.receiveSpeech(phrase, at: now, isFinal: false, utteranceID: 1)
        try await settle(650)
        model.reply(evidence: "너무 창피했어")
        try await settle()
        brain.receiveSpeech(phrase, at: now, utteranceID: 1)
        try await settle()
        assert(model.requests.isEmpty, "Finalizing an identical prefix must not duplicate inference")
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
        var direct: [OSOEmotion] = []
        let brain = OSOEmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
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
