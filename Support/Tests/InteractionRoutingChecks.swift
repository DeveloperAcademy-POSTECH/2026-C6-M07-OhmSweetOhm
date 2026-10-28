import Foundation
import CoreGraphics

/// Host-only speech adapter: the production coordinator and intelligence run
/// unchanged, with microphone recognition replaced by deterministic callbacks.
@MainActor final class OSOGreetingSpeechController {
    private(set) var utteranceID: UInt64 = 0
    private var onUtterance: ((String, Bool, UInt64) -> Void)?
    private var onTranscriptChanged: ((String, UInt64) -> Void)?
    private var onVoiceActivity: ((Bool) -> Void)?
    func start(onWord: @escaping @MainActor (TimeInterval) -> Void,
               onUtterance: @escaping @MainActor (String, Bool, UInt64) -> Void,
               onTranscriptChanged: @escaping @MainActor (String, UInt64) -> Void,
               onVoiceActivity: @escaping @MainActor (Bool) -> Void) async {
        self.onUtterance = onUtterance
        self.onTranscriptChanged = onTranscriptChanged
        self.onVoiceActivity = onVoiceActivity
    }
    func utter(_ text: String, id: UInt64, isFinal: Bool = true) {
        utteranceID = id
        onTranscriptChanged?(text, id)
        onUtterance?(text, isFinal, id)
    }
    func stop() { onUtterance = nil; onTranscriptChanged = nil; onVoiceActivity = nil }
}

@main struct InteractionRoutingChecks {
    @MainActor static func main() async throws {
        var prompts = 0
        var expressions: [OSOEmotion] = []
        var speechEmotion: OSOEmotion = .happy
        let brain = OSOEmotionIntelligenceController(infer: { _ in
            prompts += 1
            return speechEmotion
        }, unavailableReason: { nil }, usesHandContext: false)
        let interaction = OSOGreetingInteractionController(intelligence: brain)
        func start() async {
            await interaction.start(onGreeting: { expressions.append(.greeting) },
                                    onAngry: { expressions.append(.angry) },
                                    onEmotion: { expressions.append($0) })
        }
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
        assert(expressions == [.happy] && prompts == 1, "Speech alone must reach the actual presentation callback")
        interaction.stop()

        speechEmotion = .greeting
        await start()
        interaction.speech.utter("양파카야 안녕", id: 2)
        try await Task.sleep(for: .milliseconds(80))
        assert(expressions.last == .greeting, "Greeting speech must not require a wave")
        interaction.stop()

        // A confirmed forceful fist swing is the sole hand-only exception.
        await start()
        let before = expressions.count
        let strike = ProcessInfo.processInfo.systemUptime
        for frame in 0 ... 2 {
            interaction.receiveFist(.init(center: CGPoint(x: 0.2 + Double(frame) * 0.18, y: 0.5),
                                           area: 0.01, isFist: true, palmArea: 0.01),
                                    at: strike + Double(frame) / 15)
        }
        assert(expressions.count == before + 1 && expressions.last == .angry)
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
        assert(expressions.last == .surprised)
        interaction.stop()

        // Wink is a silent local gesture, deduplicated across partial/final speech.
        assert(OSOSpeechPhrasePolicy.isWinkRequest("윙크!"))
        assert(OSOSpeechPhrasePolicy.isWinkRequest("윙크 해 줘"))
        assert(!OSOSpeechPhrasePolicy.isWinkRequest("윙크하지 마"))
        assert(!OSOSpeechPhrasePolicy.isWinkRequest("친구가 윙크했어"))
        assert(OSOSpeechPhrasePolicy.winkRequestCount("윙크 윙크 해 줘!") == 2)
        assert(OSOSpeechPhrasePolicy.winkRequestCount("윙크 해줘요 윙크해봐") == 2)
        assert(OSOSpeechPhrasePolicy.winkRequestCount("윙크 윙크하지 마") == 0)
        assert(OSOSpeechPhrasePolicy.winkRequestCount("윙크했어 윙크") == 0)
        let eyes = OSOEmotionPresentationController()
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
        // A saved name is read for each call; revisions and final callbacks
        // must not replay the same greeting or match names inside narration.
        var savedName = "초코"
        var nameGreetings = 0
        let namedPet = OSOGreetingInteractionController(nameProvider: { savedName })
        await namedPet.start(onGreeting: { nameGreetings += 1 })
        namedPet.speech.utter("초코야!", id: 100, isFinal: false)
        namedPet.speech.utter("초코야!", id: 100)
        assert(nameGreetings == 1)
        savedName = "두부"
        namedPet.speech.utter("초코야", id: 101)
        assert(nameGreetings == 1, "The previous name must stop triggering greetings")
        namedPet.speech.utter("두부야", id: 102)
        assert(nameGreetings == 2)
        namedPet.speech.utter("두부가 귀여워", id: 103)
        namedPet.speech.utter("두부야 부르지 마", id: 104)
        assert(nameGreetings == 2, "Narration must not be treated as a name call")
        namedPet.stop()
        await namedPet.start(onGreeting: { nameGreetings += 1 })
        namedPet.speech.utter("두부", id: 102)
        assert(nameGreetings == 3, "Restart must clear name-call deduplication")
        namedPet.stop()
        assert(OSOAppPreferences.isNameCall("  COCO! ", name: "Coco"))
        assert(!OSOAppPreferences.isNameCall("아무말", name: ""))
        print("PASS: speech-only routing, local silent wink, editable-name calls with deduplication and lifecycle reset, fist protection, and camera resets")
    }
}
