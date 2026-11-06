import Foundation

@main struct SpeechEyeChecks {
    @MainActor static func main() {
        var envelope = SpeechEyeEnvelope()
        for index in 0..<50 {
            precondition(envelope.receive(decibels: -60, speaking: false, at: Double(index) * 0.02) == 1)
        }
        for index in 50..<100 { _ = envelope.receive(decibels: -16, speaking: true, at: Double(index) * 0.02) }
        precondition(envelope.scale > 1.07 && envelope.scale <= 1.08, "A strong voice gently enlarges the irises")
        let large = envelope.scale
        for index in 100..<150 { _ = envelope.receive(decibels: -65, speaking: true, at: Double(index) * 0.02) }
        precondition(envelope.scale < 0.97 && envelope.scale >= 0.96, "Gaps between syllables gently contract the irises")
        precondition(envelope.receive(decibels: .nan, speaking: true, at: 3) == envelope.scale)
        for index in 150..<200 { _ = envelope.receive(decibels: -60, speaking: false, at: Double(index) * 0.02) }
        precondition(abs(envelope.scale - 1) < 0.001, "Silence returns to the normal scale")
        var hardware: [Emotion] = []
        let eyes = EmotionPresentationController(onEmotionRequested: { hardware.append($0) })
        eyes.start()
        eyes.setSpeechIrisScale(large)
        precondition(eyes.speechIrisScale > 1.07 && eyes.displayedEmotion == .idle && hardware.isEmpty)
        eyes.setReducesMotion(true)
        eyes.setSpeechIrisScale(large)
        precondition(eyes.speechIrisScale == 1)
        eyes.setReducesMotion(false)
        eyes.setSpeechIrisScale(large)
        eyes.stop()
        precondition(eyes.speechIrisScale == 1 && hardware.isEmpty)
        print("PASS: live speech expansion/contraction, silent return, motion accessibility, and no hardware emotion changes")
    }
}
