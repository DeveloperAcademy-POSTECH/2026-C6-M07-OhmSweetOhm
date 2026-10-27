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
    func utter(_ text: String, id: UInt64) {
        utteranceID = id
        onTranscriptChanged?(text, id)
        onUtterance?(text, true, id)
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
        print("PASS: production coordinator routes speech-only emotions/greetings, ignores open-hand gestures, permits forceful fist-only Angry, and preserves speech across camera resets")
    }
}
