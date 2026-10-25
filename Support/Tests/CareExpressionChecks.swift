import Foundation

@main
struct CareExpressionChecks {
    @MainActor static func main() async throws {
        let eyes = OSOEmotionPresentationController()
        eyes.setRestingEmotion(.happy)
        eyes.start(reducesMotion: true)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .happy)
        eyes.presentImmediateEmotion(.surprised)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .surprised)
        eyes.setRestingEmotion(.disappointed)
        precondition(eyes.displayedEmotion == .surprised, "hunger must not interrupt a direct reaction")
        let lifetime = OSOEyeMotionSpec.spec(for: .surprised).totalDuration
        try await Task.sleep(for: .seconds(lifetime + 0.2))
        precondition(eyes.displayedEmotion == .disappointed)
        eyes.setRestingEmotion(.idle)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .idle)
        eyes.presentCareEmotion(.happy)
        eyes.presentImmediateEmotion(.angry)
        eyes.presentEmotion(.surprised)
        try await Task.sleep(for: .seconds(0.8))
        precondition(eyes.displayedEmotion == .happy, "direct care has priority over gestures and AI")
        try await Task.sleep(for: .seconds(OSOEyeMotionSpec.spec(for: .happy).totalDuration + 0.2))
        precondition(eyes.displayedEmotion == .idle)
        eyes.stop()
        print("PASS: initial care baseline, immediate reaction, deferred hunger update, baseline restoration")
    }
}
