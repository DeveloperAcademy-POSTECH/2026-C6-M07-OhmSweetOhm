import Foundation

@main struct NodExpressionChecks {
    @MainActor static func main() async throws {
        assert(BinaryProtocolV1.encodeExpression(.action(.nod)) == Data([1, 2, 12]))
        var requests: [CharacterExpressionRequest] = []
        let eyes = EmotionPresentationController(onExpressionRequested: { requests.append($0) })
        eyes.start()
        func closedWeight() -> CGFloat {
            eyes.sourcePose.interpolated(to: EyePose(emotion: eyes.displayedEmotion),
                                         progress: eyes.transitionProgress).closed
        }
        eyes.presentImmediately(.action(.nod))
        assert(requests == [.action(.nod)])
        try await Task.sleep(for: .milliseconds(340))
        assert(eyes.blinkPresentationPhase == .nod && eyes.blinkProgress == 1)
        assert(closedWeight() == 0 && eyes.displayedEmotion == .idle, "Nod must move eyelids without crossfading emotion geometry")
        try await Task.sleep(for: .milliseconds(300))
        assert(closedWeight() == 0 && eyes.blinkProgress == 0)
        try await Task.sleep(for: .milliseconds(500))
        assert(eyes.blinkPresentationPhase == .nod && eyes.blinkProgress == 1)
        assert(closedWeight() == 0 && eyes.displayedEmotion == .idle, "Nod must move eyelids without crossfading emotion geometry")
        try await Task.sleep(for: .milliseconds(1000))
        assert(eyes.displayedEmotion == .idle && eyes.sourcePose.closed == 0)
        assert(requests == [.action(.nod)], "Nod must send exactly one action, with no eye emotion packets")
        eyes.presentImmediately(.action(.nod))
        try await Task.sleep(for: .milliseconds(250))
        eyes.stop()
        try await Task.sleep(for: .milliseconds(1000))
        assert(eyes.sourcePose.closed == 0 && eyes.blinkProgress == 0)
        assert(requests == [.action(.nod), .action(.nod)])
        try await checkSpeechDurationTrigger()
        try await checkStoryTrigger()
        print("PASS: action 12 packet, two Closed Down Fast blinks, one trigger, and stop cancellation")
    }

    @MainActor static func checkSpeechDurationTrigger() async throws {
        var requests: [CharacterExpressionRequest] = []
        let eyes = EmotionPresentationController(onExpressionRequested: { requests.append($0) })
        eyes.start()
        eyes.setAwaitingReaction(true)
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(1800))
        assert(requests.isEmpty, "Do not nod before two seconds")
        try await Task.sleep(for: .milliseconds(400))
        assert(requests == [.action(.nod)], "Speech alone must send action 12 before any emotion decision")
        assert(eyes.awaitingReaction && eyes.displayedEmotion == .idle)
        try await Task.sleep(for: .milliseconds(2200))
        assert(requests == [.action(.nod)], "Continuous speech must not repeat the timed nod")
        eyes.stop()
        requests.removeAll()
        eyes.start()
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(1000))
        eyes.setSpeechActive(false)
        try await Task.sleep(for: .milliseconds(1200))
        assert(requests.isEmpty, "Short speech must cancel the timed nod")
        eyes.setSpeechActive(true)
        eyes.stop()
        try await Task.sleep(for: .milliseconds(2200))
        assert(requests.isEmpty, "Stopping must cancel the timed nod")
    }

    @MainActor static func checkStoryTrigger() async throws {
        var requests: [CharacterExpressionRequest] = []
        let eyes = EmotionPresentationController(onExpressionRequested: { requests.append($0) })
        func story(_ id: UInt64, emotion: Emotion = .idle) -> ListeningDecision {
            var result = ListeningDecision(scope: .story, intent: emotion == .idle ? .listen : .celebrate,
                intensity: emotion == .idle ? 0 : 0.5, confidence: 1,
                petEmotion: emotion.modelName, summary: "", evidence: "오늘 이야기")
            result.utteranceID = id
            result.validUntil = ProcessInfo.processInfo.systemUptime + 6
            return result
        }
        eyes.start()
        eyes.defersListeningReactionsDuringSpeech = true
        eyes.setSpeechActive(true)
        var expired = story(1)
        expired.validUntil = ProcessInfo.processInfo.systemUptime - 1
        eyes.presentListeningReaction(expired)
        assert(requests.isEmpty)
        var unfinished = ListeningDecision(scope: .story, intent: .deferReaction, intensity: 0,
            confidence: 1, petEmotion: "idle", summary: "", meaning: .unfinished)
        unfinished.utteranceID = 9
        eyes.presentListeningReaction(unfinished)
        let direct = ListeningDecision(scope: .petInteraction, intent: .celebrate, intensity: 1,
            confidence: 1, petEmotion: "happy", summary: "")
        eyes.presentListeningReaction(direct)
        assert(requests.isEmpty, "Unfinished stories and pet interactions must not trigger nod")
        eyes.presentListeningReaction(story(1))
        eyes.presentListeningReaction(story(1))
        assert(requests == [.action(.nod)], "Provisional/final decisions share one utterance trigger")
        try await Task.sleep(for: .seconds(2.4))
        eyes.presentListeningReaction(story(1))
        assert(requests == [.action(.nod)], "A completed neutral story must not nod again")
        eyes.presentListeningReaction(story(2, emotion: .happy))
        assert(requests == [.action(.nod), .action(.nod)])
        assert(eyes.listeningReactionWeight == 0, "Story emotion must wait for the nod")
        try await Task.sleep(for: .seconds(2.2))
        assert(requests == [.action(.nod), .action(.nod)], "Emotion must wait while the user is speaking")
        eyes.setSpeechActive(false)
        try await Task.sleep(for: .milliseconds(150))
        assert(requests == [.action(.nod), .action(.nod), .emotion(.happy)])
        assert(eyes.listeningEmotion == .happy && eyes.listeningReactionWeight == 1)
        eyes.stop()

        requests.removeAll()
        eyes.start()
        eyes.defersListeningReactionsDuringSpeech = true
        eyes.setSpeechActive(true)
        eyes.presentListeningReaction(story(3, emotion: .happy))
        eyes.invalidateListeningTranscript()
        try await Task.sleep(for: .seconds(2.2))
        assert(requests == [.action(.nod)], "A correction must cancel the deferred emotion")
        assert(eyes.sourcePose.closed == 0)
        eyes.stop()
        requests.removeAll()
        eyes.start()
        eyes.defersListeningReactionsDuringSpeech = true
        eyes.setSpeechActive(true)
        eyes.presentListeningReaction(story(10, emotion: .happy))
        eyes.presentListeningReaction(story(11, emotion: .happy))
        assert(requests == [.action(.nod)], "A new story cannot restart an active nod")
        try await Task.sleep(for: .seconds(2.25))
        assert(requests == [.action(.nod), .action(.nod)], "Only the latest queued story follows the completed nod")
        try await Task.sleep(for: .seconds(2.25))
        assert(requests == [.action(.nod), .action(.nod)], "Emotion must wait while the user is speaking")
        eyes.setSpeechActive(false)
        try await Task.sleep(for: .milliseconds(150))
        assert(requests == [.action(.nod), .action(.nod), .emotion(.happy)])
        eyes.stop()
        requests.removeAll()
        eyes.start()
        eyes.presentListeningReaction(story(12, emotion: .happy))
        assert(requests == [.emotion(.happy)], "A decision received after speech must not play a late nod")
        eyes.stop()
        print("PASS: neutral/emotional story nods, utterance deduplication, expired decisions, and correction cancellation")
    }
}
