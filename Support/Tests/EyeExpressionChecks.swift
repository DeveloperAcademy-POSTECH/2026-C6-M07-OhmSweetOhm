import Combine
import Foundation

@main
struct EyeExpressionChecks {
    @MainActor static func main() async throws {
        assert(OSOEmotion.allCases.count == 12)
        for emotion in OSOEmotion.allCases {
            let packet = OSOBinaryProtocolV1.encodeSetEmotion(emotion)
            if emotion.rawValue <= 6 {
                assert(packet == Data([1, 1, emotion.rawValue]))
            } else {
                assert(packet == nil, "Eye-only expressions must not reach v1 firmware")
            }
        }
        let greeting = OSOEyePose(emotion: .greeting)
        let happy = OSOEyePose(emotion: .happy)
        let expectation = OSOEyePose(emotion: .expectation)
        assert(greeting.positive == 1 && greeting.positiveUpper == 0 && greeting.hearts == 1)
        assert(happy.positive == 1 && happy.positiveUpper == 1 && happy.hearts == 1)
        assert(expectation.positive == 1 && expectation.positiveUpper == 0 && expectation.hearts == 0)
        assert(expectation.configuration.starHighlightOpacity == 1 && expectation.largeHighlight == 0)
        assert(OSOEyePose(emotion: .dizzy).configuration.dizzyOpacity == 1)
        for emotion in [OSOEmotion.closedDownFast, .closedDownSlow, .closedUp] {
            let closed = OSOEyePose(emotion: emotion)
            assert(closed.closed == 1 && closed.closedUp == (emotion == .closedUp ? 1 : 0))
            let interrupted = happy.interpolated(to: closed, progress: 0.4)
            assert(interrupted.closed == 0.4)
            assert(interrupted.interpolated(to: expectation, progress: 0) == interrupted)
        }
        assert(OSOEyeMotionSpec.spec(for: .closedDownFast).enterDuration < OSOEyeMotionSpec.spec(for: .closedDownSlow).enterDuration)

        let eyes = OSOEmotionPresentationController()
        eyes.start()
        eyes.presentEmotion(.closedDownFast)
        try await Task.sleep(for: .milliseconds(200))
        assert(eyes.displayedEmotion == .closedDownFast && eyes.sourcePose.closed == 1)
        eyes.presentEmotion(.closedDownSlow)
        try await Task.sleep(for: .milliseconds(200))
        assert(eyes.displayedEmotion == .closedDownFast, "Slow closure must not finish at the fast duration")
        try await Task.sleep(for: .milliseconds(750))
        assert(eyes.displayedEmotion == .closedDownSlow)
        eyes.stop()

        // The four-second stare begins AFTER the second blink reopens.
        var closes: [TimeInterval] = []
        var reopens: [TimeInterval] = []
        var returnedToIdleAt: TimeInterval?
        let idleObservation = eyes.$displayedEmotion.removeDuplicates().sink { emotion in
            if emotion == .idle, closes.count >= 2 { returnedToIdleAt = ProcessInfo.processInfo.systemUptime }
        }
        let observation = eyes.$blinkProgress.removeDuplicates().sink { progress in
            if progress == 1 { closes.append(ProcessInfo.processInfo.systemUptime) }
            if progress == 0 { reopens.append(ProcessInfo.processInfo.systemUptime) }
        }
        eyes.start()
        eyes.presentEmotion(.questioned)
        try await Task.sleep(for: .milliseconds(1500))
        assert(eyes.displayedEmotion == .questioned && eyes.gazeLockWeight == 1)
        assert(closes.count == 2)
        let secondReopening = reopens.last!
        eyes.setSpeechActive(true)
        eyes.setSpeechActive(false)
        eyes.acknowledgeEmotion(.questioned)
        try await Task.sleep(for: .milliseconds(3200))
        assert(eyes.displayedEmotion == .questioned && closes.count == 2,
               "Speech pauses/social cues must not insert extra blinks into the stare")
        try await Task.sleep(for: .milliseconds(1700))
        assert(eyes.displayedEmotion == .idle && eyes.gazeLockWeight == 0)
        assert(closes.count == 3, "Only the neutral-return transition may add a third blink")
        assert(returnedToIdleAt! - secondReopening >= 4)
        eyes.stop()
        observation.cancel()
        idleObservation.cancel()

        // Interrupting the stare must not later restore Idle over the new pose.
        eyes.start()
        eyes.presentEmotion(.questioned)
        try await Task.sleep(for: .milliseconds(100))
        eyes.presentEmotion(.closedUp)
        try await Task.sleep(for: .milliseconds(350))
        assert(eyes.displayedEmotion == .closedUp && eyes.gazeLockWeight == 0)
        eyes.stop()
        print("PASS: twelve expressions, distinct greeting/happy/expectation, closure speed, interrupted poses, exactly two blinks plus four-second stare, and firmware v1 compatibility")
    }
}
