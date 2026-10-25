import Foundation

@main
struct EmotionAgreementChecks {
    @MainActor
    static func main() async throws {
        for emotion in [OSOEmotion.greeting, .angry, .surprised] {
            var rule = OSOEmotionAgreementRule()
            assert(rule.receiveGesture(emotion, at: 10) == nil)
            assert(rule.receiveSpeech(emotion, spokenAt: 12) == emotion)
            assert(rule.receiveGesture(emotion, at: 12.1) == nil, "Speech must be consumed once")
            rule.reset()
            assert(rule.receiveSpeech(emotion, spokenAt: 10) == nil)
            assert(rule.receiveGesture(emotion, at: 12) == emotion)
            assert(rule.receiveSpeech(emotion, spokenAt: 12.1) == nil, "Gesture must be consumed once")
        }
        var rule = OSOEmotionAgreementRule()
        assert(rule.receiveGesture(.angry, at: 10) == nil)
        assert(rule.receiveSpeech(.happy, spokenAt: 10) == nil, "Conflicting emotions must hold the pose")
        rule.reset()
        assert(rule.receiveGesture(.angry, at: 10) == nil)
        assert(rule.receiveSpeech(.angry, spokenAt: 14.01) == nil, "Stale gestures must not match")
        rule.reset()
        assert(rule.receiveSpeech(.angry, spokenAt: 10) == nil)
        assert(rule.receiveGesture(.angry, at: 14.01) == nil, "Stale speech must not match")
        rule.reset()
        assert(rule.receiveSpeech(.angry, spokenAt: 10) == nil)
        rule.invalidateSpeech()
        assert(rule.receiveGesture(.angry, at: 11) == nil, "Corrected speech must be discarded")
        rule.reset()
        assert(rule.receiveSpeech(.idle, spokenAt: 10) == nil)
        assert(rule.receiveGesture(.idle, at: 10) == nil)
        rule.reset()
        assert(rule.receiveGesture(.angry, at: 10) == nil)
        rule.reset()
        assert(rule.receiveSpeech(.angry, spokenAt: 10) == nil, "Lifecycle reset must clear gestures")

        var prompts: [String] = []
        var outputs: [OSOEmotion] = []
        let controller = OSOEmotionIntelligenceController(infer: { prompt in
            prompts.append(prompt)
            return .angry
        }, unavailableReason: { nil }, usesHandContext: false)
        controller.start { outputs.append($0) }
        let now = ProcessInfo.processInfo.systemUptime
        controller.receiveGesture("confirmed fast fist swing toward camera", at: now)
        try await Task.sleep(for: .milliseconds(30))
        assert(prompts.isEmpty && outputs.isEmpty, "Hand-only input must not call the speech classifier")
        controller.observeHand("closed fist held", at: now)
        controller.receiveSpeech("그만해", at: now, utteranceID: 1)
        try await Task.sleep(for: .milliseconds(30))
        assert(prompts.count == 1 && outputs == [.angry])
        let json = try JSONSerialization.jsonObject(with: Data(prompts[0].utf8)) as! [String: Any]
        assert(json["hand"] as? String == "speech-only classification; ignore hand gestures",
               "Speech must be classified independently, without the fist biasing its output")
        controller.stop()
        print("PASS: agreement in either order, single-input/conflict/stale rejection, consumption, speech invalidation, reset and independent speech classification")
    }
}
