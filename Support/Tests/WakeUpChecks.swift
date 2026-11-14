import Combine
import Foundation

@main
struct WakeUpChecks {
    @MainActor static func main() async throws {
        let eyes = EmotionPresentationController()
        var eyelids: [CGFloat] = []
        let observation = eyes.$blinkProgress.sink { eyelids.append($0) }

        eyes.start()
        eyes.presentWakeUp()
        assert(eyes.blinkProgress == 1 && eyes.displayedEmotion == .idle)
        assert(!eyes.canPresentGuide, "Guides must wait for the entry blinks")
        try await Task.sleep(for: .milliseconds(450))
        assert(eyes.blinkProgress == 0.55 && eyes.blinkPresentationPhase == .generalOpening)
        // Repeated lifecycle starts must not replace the wake-up sequence.
        eyes.start()
        try await Task.sleep(for: .milliseconds(1000))
        assert(eyes.blinkProgress == 1 && eyes.blinkPresentationPhase == .generalClosing)
        try await Task.sleep(for: .milliseconds(650))
        assert(eyes.blinkProgress == 0 && eyes.blinkPresentationPhase == .generalOpening)
        assert(!eyes.canPresentGuide, "An opening animation's target value is not visual completion")
        try await Task.sleep(for: .milliseconds(1700))
        assert(eyes.displayedEmotion == .greeting)
        assert(eyelids.contains(0.55))
        let guideDeadline = ProcessInfo.processInfo.systemUptime + 4
        while !eyes.canPresentGuide && ProcessInfo.processInfo.systemUptime < guideDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        assert(eyes.canPresentGuide, "Guides become ready after the complete wake-up and entry reaction")

        // Every new attached session starts closed, even on the same controller.
        eyes.stop()
        eyes.start()
        eyes.presentWakeUp()
        assert(eyes.blinkProgress == 1)
        try await Task.sleep(for: .milliseconds(100))
        eyes.stop()
        try await Task.sleep(for: .seconds(3.6))
        assert(eyes.blinkProgress == 0 && eyes.displayedEmotion == .idle)

        // A care interaction supersedes waking without a stale entry greeting.
        eyes.start()
        eyes.presentWakeUp()
        eyes.presentCareEmotion(.happy)
        try await Task.sleep(for: .milliseconds(500))
        assert(eyes.displayedEmotion == .happy)
        assert(!eyes.canPresentGuide, "An interrupted wake-up must wait for its replacement reaction")
        eyes.stop()

        eyes.start(reducesMotion: true)
        eyes.presentWakeUp()
        assert(eyes.blinkProgress == 0)
        try await Task.sleep(for: .milliseconds(100))
        assert(eyes.displayedEmotion == .greeting)
        eyes.stop()

        // Onboarding replaces the entry greeting; change the stars/text only at closure.
        var wokeForMemory = false
        var restoredAtClosure = false
        var advancedMessages = 0
        eyes.start(reducesMotion: true)
        eyes.presentWakeUp {
            wokeForMemory = true
            eyes.presentOnboardingMemory(messageCount: 3, onNextMessage: {
                advancedMessages += 1
            }) {
                assert(eyes.blinkProgress == 1)
                assert(advancedMessages == 2)
                restoredAtClosure = true
            }
        }
        try await Task.sleep(for: .milliseconds(100))
        assert(wokeForMemory && !restoredAtClosure)
        assert(eyes.displayedEmotion == .idle)
        try await Task.sleep(for: .milliseconds(3200))
        assert(advancedMessages == 1 && !restoredAtClosure)
        try await Task.sleep(for: .seconds(3))
        assert(advancedMessages == 2 && !restoredAtClosure)
        try await Task.sleep(for: .seconds(3))
        assert(restoredAtClosure && eyes.blinkProgress == 0)
        assert(eyes.displayedEmotion == .idle)
        eyes.stop()
        observation.cancel()
        print("PASS: sleepy opening, entry greeting, repeated entry, lifecycle cancellation, care interruption, and Reduce Motion")
    }
}
