import Foundation

@main
struct CareExpressionChecks {
    @MainActor static func main() async throws {
        var sent: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { sent.append($0) })
        var voiceEvents: [Emotion] = []
        eyes.onEmotionVoiceRequested = { emotion in
            precondition(eyes.displayedEmotion == emotion || eyes.listeningEmotion == emotion,
                         "Audio must be requested at the matching visual commit")
            voiceEvents.append(emotion)
        }
        eyes.start(reducesMotion: true)
        eyes.presentCareEmotion(.happy, fromHardware: true)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .happy)
        precondition(eyes.usesEatingSound)
        precondition(eyes.soundCueEmotion == .happy)
        precondition(voiceEvents == [.happy], "One voice event at the direct visual commit")
        precondition(sent.isEmpty, "hardware happy must not echo to ESP32")
        try await Task.sleep(for: .seconds(EyeMotionSpec.spec(for: .happy).totalDuration + 0.2))
        precondition(eyes.displayedEmotion == .idle)
        precondition(eyes.soundCueEmotion == .idle)
        precondition(!eyes.usesEatingSound && sent.isEmpty, "idle restore must not echo either")
        eyes.presentListeningReaction(ListeningDecision(scope: .story, intent: .concern,
            intensity: 1, confidence: 1, petEmotion: "disappointed", summary: ""))
        precondition(eyes.listeningVoiceCueID == 1 && eyes.listeningEmotion == .disappointed,
                     "Story reactions must expose their own matching voice cue")
        precondition(sent == [.disappointed], "New speech must reach BLE after a hardware-origin reaction")
        precondition(voiceEvents == [.happy, .disappointed], "Story expression uses the same synchronized audio path")
        sent.removeAll()
        eyes.presentCareEmotion(.happy)
        try await Task.sleep(for: .seconds(0.8))
        precondition(sent == [.happy] && !eyes.usesEatingSound, "app emotion still reaches hardware")
        precondition(voiceEvents == [.happy, .disappointed, .happy], "Neutral restoration must stay silent")
        eyes.stop()
        print("PASS: hardware carrot happy and idle restoration work without farm state or BLE echo")
    }
}
