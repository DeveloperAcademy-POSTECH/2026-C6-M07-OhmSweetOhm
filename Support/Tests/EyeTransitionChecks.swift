import Combine
import Foundation

@main
struct EyeTransitionChecks {
    @MainActor static func main() async throws {
        for emotion in [OSOEmotion.greeting, .happy, .expectation, .surprised,
                        .questioned, .disappointed, .angry, .dizzy] {
            let spec = OSOEyeMotionSpec.spec(for: emotion)
            guard case let .blinkSwap(blink) = spec.enterTransitionStyle else {
                fatalError("An open expression must change behind a blink")
            }
            let eyes = OSOEmotionPresentationController()
            let started = ProcessInfo.processInfo.systemUptime
            var swapped = false
            let observation = eyes.$displayedEmotion.sink { value in
                if value == emotion {
                    assert(eyes.blinkProgress == 1)
                    assert(eyes.blinkPresentationPhase == .generalClosing)
                    assert(ProcessInfo.processInfo.systemUptime - started >= blink.closeDuration + blink.closedHoldDuration - 0.015)
                    swapped = true
                }
            }
            eyes.start()
            eyes.presentEmotion(emotion)
            try await Task.sleep(for: .milliseconds(25))
            assert(eyes.displayedEmotion == .idle && eyes.sourcePose == OSOEyePose(emotion: .idle))
            try await Task.sleep(for: .seconds(blink.totalDuration + 0.06))
            assert(swapped && eyes.sourcePose == OSOEyePose(emotion: emotion))
            eyes.stop()
            observation.cancel()
        }

        // Replace a decision during closing: finish the same blink rather than
        // exposing the superseded expression or closing twice.
        let eyes = OSOEmotionPresentationController()
        var visible: [OSOEmotion] = []
        var closes = 0
        let emotions = eyes.$displayedEmotion.removeDuplicates().sink { visible.append($0) }
        let blinks = eyes.$blinkProgress.removeDuplicates().sink { if $0 == 1 { closes += 1 } }
        eyes.start()
        eyes.presentEmotion(.disappointed)
        try await Task.sleep(for: .milliseconds(60))
        eyes.presentEmotion(.angry)
        try await Task.sleep(for: .milliseconds(550))
        assert(visible == [.idle, .angry] && closes == 1)
        assert(eyes.sourcePose == OSOEyePose(emotion: .angry))
        eyes.stop()
        emotions.cancel()
        blinks.cancel()
        print("PASS: all open expressions swap only under closed lids, differentiated timing, and one inherited blink for an interrupted decision")
    }
}
