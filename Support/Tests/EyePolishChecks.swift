import Combine
import Foundation

@main
struct EyePolishChecks {
    @MainActor static func main() async throws {
        // Render-state invariants for the reported unwanted stars.
        for emotion in [OSOEmotion.greeting, .happy] {
            let render = OSOEyePose(emotion: emotion).renderConfiguration()
            assert(render.heartHighlightOpacity == 1 && render.sparkleOpacity == 0)
            assert(render.largeHighlightOpacity == 0)
        }
        let angry = OSOEyePose(emotion: .angry).renderConfiguration()
        assert(angry.sparkleOpacity == 0 && angry.starHighlightOpacity == 0)
        let expectation = OSOEyePose(emotion: .expectation).renderConfiguration()
        assert(expectation.starHighlightOpacity == 1 && expectation.heartHighlightOpacity == 0)
        let centerX = (OSOEyeGeometry.scleraOrigins[0].x + OSOEyeGeometry.scleraOrigins[1].x
                       + OSOEyeGeometry.scleraSize.width) / 2 + OSOEyeGeometry.centeringOffset.width
        let centerY = OSOEyeGeometry.scleraOrigins[0].y + OSOEyeGeometry.scleraSize.height / 2
            + OSOEyeGeometry.centeringOffset.height
        assert(abs(centerX - OSOEyeGeometry.stageSize.width / 2) < 0.001)
        assert(abs(centerY - OSOEyeGeometry.stageSize.height / 2) < 0.001)
        assert(OSOBlinkMotionSpec.standard.closedHoldDuration >= 2.0 / 30,
               "The fully closed pose must survive at least two 30Hz frames")

        // Make the natural blink become due DURING a social blink's reopening.
        // Target progress already equals zero then, but the eyelids are still
        // opening on screen; no second blink may take over.
        let quickIdle = OSOBlinkMotionSpec(idleInterval: 0.2 ... 0.2, closeDuration: 0.12,
                                          closedHoldDuration: 0.075, openDuration: 0.22,
                                          emotionBlinkInterval: 0.5 ... 0.5)
        let eyes = OSOEmotionPresentationController(blinkSpec: quickIdle, tensionSpec: .angry,
                                                   onEmotionRequested: { _ in })
        var ordinaryCloses = 0
        var socialCloses = 0
        let ordinary = eyes.$blinkProgress.removeDuplicates().sink { if $0 == 1 { ordinaryCloses += 1 } }
        let social = eyes.$socialBlinkProgress.removeDuplicates().sink { if $0 == 1 { socialCloses += 1 } }
        eyes.start()
        eyes.setSpeechActive(true)
        eyes.setSpeechActive(false)
        try await Task.sleep(for: .milliseconds(850))
        assert(socialCloses == 1 && ordinaryCloses == 0,
               "Pause and natural blink must share the complete close/hold/open reservation")
        eyes.stop()
        ordinary.cancel()
        social.cancel()

        // Entry and neutral return are intentional transition blinks. There
        // must be no random extra blinks between these two changes.
        var semanticCloses = 0
        let reactions = OSOEmotionPresentationController()
        let observation = reactions.$blinkProgress.removeDuplicates().sink { if $0 == 1 { semanticCloses += 1 } }
        reactions.start()
        reactions.presentEmotion(.happy)
        try await Task.sleep(for: .milliseconds(2800))
        assert(reactions.displayedEmotion == .idle && semanticCloses == 2)
        reactions.stop()
        observation.cancel()
        print("PASS: heart/angry sparkle suppression, centered geometry, visible full closure, social/natural blink arbitration through reopening, and only the two intentional transition blinks")
    }
}
