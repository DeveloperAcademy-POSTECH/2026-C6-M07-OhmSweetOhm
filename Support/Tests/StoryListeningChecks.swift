import Combine
import Foundation

@MainActor private final class StoryReasoner {
    var requests: [(String, CheckedContinuation<ListeningDecision, Error>)] = []
    func infer(_ prompt: String) async throws -> ListeningDecision {
        try await withCheckedThrowingContinuation { requests.append((prompt, $0)) }
    }
    func reply(_ decision: ListeningDecision) {
        let request = requests.removeFirst()
        let input = try! JSONSerialization.jsonObject(with: Data(request.0.utf8)) as! [String: Any]
        let grounded = ListeningDecision(scope: decision.scope, intent: decision.intent,
                                           intensity: decision.intensity, confidence: decision.confidence,
                                           petEmotion: decision.petEmotion, summary: decision.summary,
                                           meaning: decision.meaning,
                                           evidence: decision.evidence.isEmpty ? input["utterance"] as! String : decision.evidence)
        request.1.resume(returning: grounded)
    }
}

@main struct StoryListeningChecks {
    static func decision(_ intent: ListeningIntent = .concern, confidence: Double = 0.9,
                         scope: ListeningDecision.Scope = .story, petEmotion: String = "idle",
                         summary: String = "발표 중 말을 잊어 창피했지만 친구들의 칭찬에 안도함") -> ListeningDecision {
        .init(scope: scope, intent: intent, intensity: 0.6, confidence: confidence,
              petEmotion: petEmotion, summary: summary)
    }

    @MainActor static func main() async throws {
        checkOpportunities()
        checkListeningSounds()
        try await checkListeningReceiptPresentation()
        checkStoryMemory()
        checkMildRendering()
        checkFullStoryExpressions()
        checkExpressionHandoffRendering()
        try await checkLatestStoryOnly()
        checkRapidEmotionChanges()
        checkListeningHardwareOutput()
        try await checkStoryFirmwarePackets()
        try await checkSilentPresentation()
        try await checkPendingPresentation()
        print("PASS: flow-based local nods, bounded corrected story memory, incomplete/uncertain deferral, latest-only AI reactions, independent hand policy, silent mild expressions, and listening interruption")
    }

    static func checkOpportunities() {
        var cues = ListeningCueScheduler()
        cues.observeSpeech(true, at: 0)
        cues.observeTranscript("오늘 발표했는데", isFinal: false, at: 1)
        assert(!cues.takeOpportunity(at: 1.1))
        assert(cues.takeOpportunity(at: 1.21))
        cues.didPerform(at: 1.21)
        assert(!cues.takeOpportunity(at: 1.4))
        cues.observeTranscript("중간에 말을 까먹었어", isFinal: true, at: 2)
        assert(!cues.takeOpportunity(at: 2.21), "No more than one backchannel in three seconds")
        assert(!cues.takeOpportunity(at: 6), "An old opportunity must never wait until cooldown expires")
        cues.observeTranscript("너무 창피했어", isFinal: true, at: 6)
        cues.invalidateTranscript()
        assert(!cues.takeOpportunity(at: 6.3), "A correction removes the pending opportunity")
        cues.observeTranscript("근데 친구들이 잘했다고 했어", isFinal: true, at: 7)
        assert(cues.takeOpportunity(at: 7.3))
        cues.didPerform(at: 7.3)
        assert(!cues.takeOpportunity(at: 50), "Silence must not generate timer-based nods")
        cues.observeTranscript("괜찮아졌어", isFinal: true, at: 51)
        assert(!cues.takeOpportunity(at: 53), "Expired opportunities are discarded")
        var longSpeech = ListeningCueScheduler()
        longSpeech.observeSpeech(true, at: 0)
        longSpeech.observeTranscript("아주 오래 이어지는 이야기", isFinal: false, at: 9)
        assert(!longSpeech.takeOpportunity(at: 9.3), "Elapsed speech time alone must not trigger a nod")
    }

    static func checkListeningSounds() {
        var policy = ListeningSoundPolicy()
        policy.observeSpeech(true, at: 0)
        assert(!policy.takeOpportunity(at: 0.3), "Noise without a transcript must stay silent")
        policy.observeTranscript("오늘 발표했어", at: 1)
        assert(!policy.takeOpportunity(at: 1.3), "Do not acknowledge over active speech")
        policy.observeSpeech(false, at: 2)
        assert(!policy.takeOpportunity(at: 2.05))
        assert(policy.takeOpportunity(at: 2.2))
        assert(!policy.takeOpportunity(at: 2.4), "One sound per opportunity")
        policy.observeSpeech(true, at: 3)
        policy.observeTranscript("정말 즐거웠어", at: 3.1)
        policy.observeSpeech(false, at: 4)
        assert(!policy.takeOpportunity(at: 4.2), "Continuation stays silent")
        assert(!policy.takeOpportunity(at: 30), "Silence alone never makes a sound")
        policy.observeSpeech(true, at: 31)
        policy.observeTranscript("정말 즐거웠어", at: 31.1)
        policy.observeSpeech(false, at: 32)
        assert(policy.takeOpportunity(at: 32.2), "The same words in a new conversation can be acknowledged")
        policy.observeSpeech(true, at: 41)
        policy.observeTranscript("다시 말할게", at: 41.1)
        policy.observeSpeech(false, at: 42)
        assert(!policy.takeOpportunity(at: 42.2), "12-second cooldown applies across conversations")
        assert(!policy.takeOpportunity(at: 44.3), "Cooldown cannot revive an expired cue")
        var revised = ListeningSoundPolicy()
        revised.observeTranscript("오늘", at: 0)
        assert(!revised.takeOpportunity(at: 0.3), "Transcript-only fallback must not talk over an undetected voice")
        revised.observeSpeech(true, at: 0.4)
        revised.observeSpeech(false, at: 1)
        revised.invalidate()
        assert(!revised.takeOpportunity(at: 1.2))
    }

    @MainActor static func checkListeningReceiptPresentation() async throws {
        let eyes = EmotionPresentationController()
        eyes.start(reducesMotion: true)
        let initialSound = eyes.listeningSoundCueID
        eyes.setSpeechActive(true)
        eyes.observeListeningTranscript("오늘 발표했어", isFinal: false)
        assert(eyes.listeningGazeWeight == 1, "Pupil attention publishes without waiting for an API")
        try await Task.sleep(for: .milliseconds(180))
        assert(eyes.listeningSoundCueID == initialSound, "No sound during speech")
        eyes.setSpeechActive(false)
        eyes.observeListeningTranscript("오늘 발표했어", isFinal: true)
        eyes.setAwaitingReaction(true)
        let limit = ProcessInfo.processInfo.systemUptime + 1
        while eyes.listeningSoundCueID == initialSound, ProcessInfo.processInfo.systemUptime < limit {
            try await Task.sleep(for: .milliseconds(20))
        }
        assert(eyes.listeningSoundCueID == initialSound + 1, "The confirmed pause awaiting a judgment emits one listening cue")
        assert(eyes.soundCueID == 0, "Listening feedback never emits an emotional sound or motor cue")
        eyes.stop()
        assert(eyes.listeningGazeWeight == 0, "Leaving the eye screen releases pupil attention")
        let stoppedSound = eyes.listeningSoundCueID
        try await Task.sleep(for: .milliseconds(200))
        assert(eyes.listeningSoundCueID == stoppedSound, "No late cue after stop")
        let happy = ListeningDecision(scope: .story, intent: .celebrate, intensity: 1,
                                         confidence: 1, petEmotion: "happy", summary: "", evidence: "기분이 좋았어")
        eyes.presentListeningReaction(happy)
        assert(eyes.listeningReactionWeight == 0, "A stopped eye screen must not render an AI result")
        eyes.start(reducesMotion: true)
        eyes.presentListeningReaction(happy)
        assert(eyes.listeningReactionWeight == 1 && eyes.listeningEmotion == .happy,
               "Returning to the eye screen restores presentation independently of AI state")
        eyes.stop()
    }

    static func checkStoryMemory() {
        var memory = StoryConversation()
        memory.record(id: 1, text: "발표 중 말을 까먹었어", at: 0)
        memory.updateSummary("발표가 힘들었음", at: 1)
        memory.record(id: 2, text: "친구들이 잘했다고 해줘서 괜찮아졌어", at: 50)
        assert(memory.snapshot(excluding: 2, at: 51).recentTurns == ["발표 중 말을 까먹었어"])
        assert(!memory.snapshot(excluding: 2, at: 51).summary.isEmpty, "Context survives a pause longer than 30 seconds")
        memory.record(id: 2, text: "아니 사실은 여전히 힘들었어", at: 52)
        let corrected = memory.snapshot(excluding: nil, at: 53)
        assert(corrected.summary.isEmpty && corrected.recentTurns.last == "아니 사실은 여전히 힘들었어")
        for id in UInt64(3) ... 15 { memory.record(id: id, text: String(repeating: "가", count: 900), at: Double(id + 60)) }
        assert(memory.snapshot(excluding: nil, at: 80).recentTurns.count == 8)
        assert(memory.snapshot(excluding: nil, at: 80).recentTurns.allSatisfy { $0.count == 800 })
        assert(memory.snapshot(excluding: nil, at: 800).recentTurns.isEmpty)
        assert(!SpeechPhrasePolicy.canCommit("오늘 발표했는데…"))
        assert(!SpeechPhrasePolicy.canCommit("친구들이 칭찬했고"))
        assert(SpeechPhrasePolicy.canCommit("근데 친구들이 잘했다고 해줘서 괜찮아졌어"))
    }

    @MainActor static func checkRapidEmotionChanges() {
        let eyes = EmotionPresentationController()
        eyes.start()
        eyes.setSpeechActive(true)
        for intent in [ListeningIntent.concern, .celebrate, .surprise, .concern] {
            eyes.presentListeningReaction(decision(intent))
            assert(eyes.listeningIntent == intent && eyes.listeningReactionWeight > 0)
        }
        eyes.presentListeningReaction(decision(.concern))
        assert(eyes.listeningReactionStatus.contains("같은 경청 반응"))
        eyes.presentListeningReaction(decision(.listen))
        assert(eyes.listeningIntent == nil && eyes.listeningReactionWeight == 0,
               "Clear neutral listening must release an earlier worried expression")
        assert(eyes.displayedEmotion == .idle && eyes.soundCueID == 0)
        eyes.stop()
    }

    @MainActor static func checkFullStoryExpressions() {
        let eyes = EmotionPresentationController()
        eyes.start()
        eyes.setSpeechActive(true)
        for emotion in [Emotion.happy, .angry, .surprised, .questioned, .disappointed, .expectation] {
            let reaction = decision(emotion == .happy || emotion == .expectation ? .celebrate
                : emotion == .surprised ? .surprise : .concern, petEmotion: emotion.modelName)
            assert(reaction.storyEmotion == emotion)
            eyes.presentListeningReaction(reaction)
            assert(eyes.listeningEmotion == emotion && eyes.listeningReactionWeight == 1,
                   "Every story emotion must show its full existing eye expression during speech")
            let rendered = EyePose(emotion: .idle).renderConfiguration(
                listeningWeight: eyes.listeningReactionWeight, listeningEmotion: eyes.listeningEmotion)
            assert(rendered == EyePose(emotion: emotion).renderConfiguration(),
                   "Story eyes must match the existing emotion rendering, including hearts and angry lids")
        }
        assert(eyes.displayedEmotion == .idle && eyes.soundCueID == 0,
               "Story expressions must not play a voice over the user's speech")
        eyes.stop()
    }

    static func checkExpressionHandoffRendering() {
        let neutral = EyePose(emotion: .idle)
        let worried = EyePose(emotion: .disappointed)
        let happy = EyePose(emotion: .happy)
        let start = neutral.renderConfiguration(listeningWeight: 1, listeningEmotion: .happy,
            listeningSourcePose: worried, listeningTransitionProgress: 0)
        let middle = neutral.renderConfiguration(listeningWeight: 1, listeningEmotion: .happy,
            listeningSourcePose: worried, listeningTransitionProgress: 0.5)
        let end = neutral.renderConfiguration(listeningWeight: 1, listeningEmotion: .happy,
            listeningSourcePose: worried, listeningTransitionProgress: 1)
        assert(start == worried.renderConfiguration() && end == happy.renderConfiguration())
        assert(middle == worried.interpolated(to: happy, progress: 0.5).renderConfiguration())
        assert(middle != neutral.renderConfiguration(), "A changed feeling morphs directly instead of passing through neutral")
    }

    static func checkMildRendering() {
        let pose = EyePose(emotion: .idle)
        let neutral = pose.renderConfiguration(attention: 1)
        let happy = pose.renderConfiguration(attention: 1, listeningIntent: .celebrate, listeningWeight: 0.4)
        let worried = pose.renderConfiguration(attention: 1, listeningIntent: .concern, listeningWeight: 0.4)
        let surprised = pose.renderConfiguration(attention: 1, listeningIntent: .surprise, listeningWeight: 0.4)
        assert(happy.lowerLidProgress > neutral.lowerLidProgress && happy.heartHighlightOpacity == 0)
        assert(worried.disappointedLidProgress > 0 && worried.disappointedLidProgress < 0.5)
        assert(worried.angryLidProgress == 0)
        assert(surprised.irisAssemblyScale > neutral.irisAssemblyScale)
        assert(decision(confidence: 0.4).expressiveIntent == nil)
        assert(decision(.deferReaction).expressiveIntent == nil)
    }

    @MainActor static func settle() async throws { try await Task.sleep(for: .milliseconds(60)) }
    @MainActor static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    @MainActor static func checkLatestStoryOnly() async throws {
        let reasoner = StoryReasoner()
        var reactions: [ListeningDecision] = []
        var direct: [Emotion] = []
        let brain = EmotionIntelligenceController(unavailableReason: { nil }, usesHandContext: false,
                                                     minimumListeningInterval: 0, inferListening: reasoner.infer)
        brain.start(onEmotion: { direct.append($0) }, onListeningReaction: { reactions.append($0) })
        brain.receiveSpeech("오늘 발표했는데…", at: now, utteranceID: 1)
        try await settle()
        assert(reasoner.requests.isEmpty)
        brain.receiveSpeech("발표 중 말을 잊었어", at: now, utteranceID: 2)
        try await settle()
        assert(reasoner.requests.count == 1)
        brain.receiveVoiceActivity(true, utteranceID: 3)
        brain.invalidateSpeech()
        brain.receiveSpeech("근데 친구들이 칭찬해줘서 마음이 놓였어", at: now, utteranceID: 3)
        brain.receiveVoiceActivity(false, utteranceID: 3)
        reasoner.reply(decision(.concern, summary: "창피한 상태"))
        try await settle()
        assert(reactions.isEmpty && reasoner.requests.count == 1)
        let payload = try JSONSerialization.jsonObject(with: Data(reasoner.requests[0].0.utf8)) as! [String: Any]
        assert(payload["storyContext"] != nil)
        reasoner.reply(decision(.celebrate))
        try await settle()
        assert(reactions.map(\.intent) == [.celebrate] && direct.isEmpty)
        brain.receiveSpeech("아니 사실은 아직 힘들어", at: now, utteranceID: 4)
        try await settle()
        let correction = try JSONSerialization.jsonObject(with: Data(reasoner.requests[0].0.utf8)) as! [String: Any]
        assert((correction["storyContext"] as! [String: Any])["summary"] as? String == "")
        brain.resetHand()
        reasoner.reply(decision(.concern, confidence: 0.4))
        try await settle()
        assert(reactions.last?.confidence == 0.4 && reactions.last?.expressiveIntent == nil)
        brain.receiveVoiceActivity(true, utteranceID: 5)
        brain.receiveSpeech("그래도 지금은 괜찮아", at: now, utteranceID: 5)
        try await settle()
        let beforeSpeechEnd = reactions.count
        reasoner.reply(decision(.celebrate))
        try await settle()
        assert(reactions.count == beforeSpeechEnd + 1, "A grounded story response can emote during ongoing speech")
        brain.receiveVoiceActivity(false, utteranceID: 5)
        assert(reactions.count == beforeSpeechEnd + 1 && reactions.last?.intent == .celebrate)
        brain.stop()
        brain.start(onEmotion: { direct.append($0) }, onListeningReaction: { reactions.append($0) })
        brain.receiveSpeech("다시 만나서 반가워", at: now, utteranceID: 1)
        try await settle()
        let restart = try JSONSerialization.jsonObject(with: Data(reasoner.requests[0].0.utf8)) as! [String: Any]
        assert(((restart["storyContext"] as! [String: Any])["recentTurns"] as! [String]).isEmpty)
        reasoner.reply(decision(.listen, scope: .petInteraction, petEmotion: "greeting"))
        try await settle()
        assert(direct == [.greeting], "Direct speech interactions use the independent expression callback")
        brain.receiveSpeech("오늘은 힘들었어", at: now, utteranceID: 2)
        try await settle()
        let before = reactions.count
        brain.stop()
        reasoner.reply(decision(.concern))
        try await settle()
        assert(reactions.count == before)

        let expiringReasoner = StoryReasoner()
        let expiring = EmotionIntelligenceController(unavailableReason: { nil }, decisionLifetime: 0.1,
                                                         usesHandContext: false, inferListening: expiringReasoner.infer)
        expiring.start(onEmotion: { _ in fatalError("Expired direct response") },
                       onListeningReaction: { _ in fatalError("Expired story response") })
        expiring.receiveSpeech("오늘 힘들었어", at: now, utteranceID: 1)
        try await Task.sleep(for: .milliseconds(200))
        expiringReasoner.reply(decision(.concern))
        try await settle()
        assert(!expiring.isAwaitingReaction)
        expiring.stop()
    }

    @MainActor static func waitForNod(_ eyes: EmotionPresentationController) async throws {
        let deadline = ProcessInfo.processInfo.systemUptime + 0.8
        while eyes.listeningNodOffset == 0 && ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor static func checkPendingPresentation() async throws {
        for scenario in ["release", "latest", "correction", "question", "expired", "stop", "neutral"] {
            let eyes = EmotionPresentationController()
            eyes.start(reducesMotion: true)
            eyes.presentEmotion(.greeting)
            try await Task.sleep(for: .milliseconds(220))
            eyes.setSpeechActive(true)
            var worried = ListeningDecision(scope: .story, intent: .concern, intensity: 0.6,
                confidence: 0.95, petEmotion: "disappointed", summary: "", evidence: "너무 창피했어")
            worried.validUntil = ProcessInfo.processInfo.systemUptime + (scenario == "expired" ? 0.1 : 4)
            eyes.presentListeningReaction(worried)
            assert(eyes.listeningReactionStatus.contains("표시 대기"))
            switch scenario {
            case "latest":
                eyes.observeListeningTranscript("너무 창피했어 근데", isFinal: false)
                assert(eyes.listeningReactionStatus.contains("대기 반응 취소"))
                var happy = ListeningDecision(scope: .story, intent: .celebrate, intensity: 0.6,
                    confidence: 0.95, petEmotion: "happy", summary: "", evidence: "괜찮아졌어")
                happy.validUntil = ProcessInfo.processInfo.systemUptime + 4
                eyes.presentListeningReaction(happy)
            case "correction": eyes.invalidateListeningTranscript()
            case "question": eyes.observeListeningTranscript("너무 창피했어?", isFinal: false)
            case "stop": eyes.stop()
            case "neutral": eyes.presentListeningReaction(decision(.listen))
            default: break
            }
            try await Task.sleep(for: .milliseconds(2800))
            if scenario == "release" || scenario == "latest" {
                assert(eyes.listeningReactionWeight == 1)
                assert(eyes.listeningEmotion == (scenario == "latest" ? .happy : .disappointed))
            } else {
                assert(eyes.listeningReactionWeight == 0, "Canceled or expired pending reactions must never replay: \(scenario)")
            }
            eyes.stop()
        }
    }

    @MainActor static func checkSilentPresentation() async throws {
        var commands: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { commands.append($0) })
        eyes.start()
        eyes.setSpeechActive(true)
        eyes.presentListeningReaction(decision(.deferReaction))
        assert(eyes.listeningReactionWeight == 0)
        eyes.observeListeningTranscript("오늘 발표했는데", isFinal: false)
        try await waitForNod(eyes)
        assert(eyes.listeningNodOffset > 0, "A local boundary cue works during long speech")
        assert(eyes.soundCueID == 0 && commands.isEmpty)
        try await Task.sleep(for: .milliseconds(500))
        eyes.setSpeechActive(false)
        eyes.presentListeningReaction(decision())
        assert(eyes.listeningReactionWeight > 0 && eyes.displayedEmotion == .idle)
        assert(eyes.soundCueID == 0 && commands == [.disappointed])
        eyes.invalidateListeningTranscript()
        assert(eyes.listeningReactionWeight == 0)
        eyes.setSpeechActive(true)
        eyes.stop()
        try await Task.sleep(for: .milliseconds(350))
        assert(eyes.listeningNodOffset == 0 && eyes.listeningReactionWeight == 0 && eyes.soundCueID == 0)

        // AI expressions publish immediately during a nod; corrections still cancel them.
        eyes.start()
        eyes.setSpeechActive(true)
        eyes.observeListeningTranscript("중간에 말을 까먹었어", isFinal: true)
        try await waitForNod(eyes)
        assert(eyes.listeningNodOffset > 0)
        eyes.setSpeechActive(false)
        eyes.presentListeningReaction(decision())
        assert(eyes.listeningReactionWeight > 0, "A nod must not delay a grounded expression")
        eyes.invalidateListeningTranscript()
        try await Task.sleep(for: .milliseconds(800))
        assert(eyes.listeningReactionWeight == 0 && commands == [.disappointed, .disappointed] && eyes.soundCueID == 0)
        eyes.stop()

        eyes.start()
        eyes.presentListeningReaction(decision(.celebrate))
        assert(eyes.listeningReactionWeight > 0)
        eyes.setSpeechActive(true)
        assert(eyes.listeningReactionWeight > 0, "Ordinary continued speech must not erase a valid mild reaction")
        eyes.setSpeechActive(false)
        try await Task.sleep(for: .milliseconds(2000))
        assert(eyes.listeningReactionWeight == 0 && eyes.attentionWeight == 1,
               "Empathy must return to user-facing listening before attention releases")
        assert(eyes.soundCueID == 0 && commands == [.disappointed, .disappointed, .happy])
        eyes.stop()
    }

    @MainActor static func checkListeningHardwareOutput() {
        var commands: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { commands.append($0) })
        let happy = decision(.celebrate, petEmotion: "happy")
        eyes.presentListeningReaction(happy)
        assert(commands.isEmpty, "Inactive reactions must not reach hardware")
        eyes.start(reducesMotion: true)
        var expired = happy
        expired.validUntil = ProcessInfo.processInfo.systemUptime - 1
        eyes.presentListeningReaction(expired)
        eyes.presentListeningReaction(decision(.deferReaction))
        assert(commands.isEmpty, "Expired and deferred reactions must not reach hardware")
        eyes.presentListeningReaction(happy)
        assert(commands == [.happy], "An accepted speech expression must reach the BLE callback")
        eyes.presentListeningReaction(happy)
        assert(commands == [.happy], "Throttled repeat reactions must not send another command")
        eyes.presentListeningReaction(decision(.concern, petEmotion: "disappointed"))
        assert(commands == [.happy, .disappointed], "A changed speech emotion must reach hardware")
        eyes.invalidateListeningTranscript()
        assert(commands == [.happy, .disappointed], "Visual cancellation must not replay a motor command")
        assert(eyes.soundCueID == 0, "Speech reactions must remain silent")
        eyes.stop()
    }

    @MainActor static func checkStoryFirmwarePackets() async throws {
        var packets: [Data] = []
        let eyes = EmotionPresentationController(onExpressionRequested: { request in
            if case let .emotion(emotion) = request,
               let packet = BinaryProtocolV1.encodeSetEmotion(emotion) {
                packets.append(packet)
            }
        })
        eyes.start(reducesMotion: true)
        // This is the same entry point used by the fist callback.
        eyes.presentImmediateEmotion(.angry)
        for _ in 0..<100 {
            if !packets.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let fistPacket = Data([0x01, 0x01, 0x06])
        assert(packets == [fistPacket], "Fist Angry must send the v1 emotion packet")
        eyes.stop()

        let cases: [(Emotion, ListeningIntent, UInt8)] = [
            (.angry, .concern, 0x06), (.happy, .celebrate, 0x02),
            (.surprised, .surprise, 0x03), (.questioned, .surprise, 0x04),
            (.disappointed, .concern, 0x05), (.expectation, .celebrate, 0x02),
        ]
        for (emotion, intent, code) in cases {
            packets.removeAll()
            eyes.start(reducesMotion: true)
            // A preceding hardware care event must not suppress a new AI story.
            eyes.presentEmotion(.happy, fromHardware: true)
            eyes.stop()
            eyes.start(reducesMotion: true)
            eyes.presentListeningReaction(decision(intent, petEmotion: emotion.modelName))
            assert(eyes.listeningEmotion == emotion, "Keep the AI eye expression, including Expectation")
            assert(packets == [Data([0x01, 0x01, code])], "Each accepted story emotion must emit one firmware packet")
            if emotion == .angry {
                assert(packets == [fistPacket], "AI Angry and fist Angry must send identical packets")
            }
            eyes.stop()
        }
    }
}
