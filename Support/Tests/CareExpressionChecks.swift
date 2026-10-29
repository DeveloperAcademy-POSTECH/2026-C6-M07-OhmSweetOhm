import Foundation

@main
struct CareExpressionChecks {
    @MainActor static func main() async throws {
        var sent: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { sent.append($0) })
        eyes.start(reducesMotion: true)
        eyes.presentCareEmotion(.happy, fromHardware: true)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .happy)
        precondition(eyes.usesEatingSound)
        precondition(sent.isEmpty, "hardware happy must not echo to ESP32")
        try await Task.sleep(for: .seconds(EyeMotionSpec.spec(for: .happy).totalDuration + 0.2))
        precondition(eyes.displayedEmotion == .idle)
        precondition(!eyes.usesEatingSound && sent.isEmpty, "idle restore must not echo either")
        eyes.presentListeningReaction(ListeningDecision(scope: .story, intent: .concern,
            intensity: 1, confidence: 1, petEmotion: "disappointed", summary: ""))
        precondition(sent == [.disappointed], "New speech must reach BLE after a hardware-origin reaction")
        sent.removeAll()
        eyes.presentCareEmotion(.happy)
        try await Task.sleep(for: .seconds(0.8))
        precondition(sent == [.happy] && !eyes.usesEatingSound, "app emotion still reaches hardware")
        eyes.stop()
        print("PASS: hardware carrot happy and idle restoration work without farm state or BLE echo")
    }
}
