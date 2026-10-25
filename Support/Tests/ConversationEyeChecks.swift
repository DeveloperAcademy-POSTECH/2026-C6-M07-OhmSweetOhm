import Foundation
import CoreGraphics

@main
struct ConversationEyeChecks {
    @MainActor
    static func main() async throws {
        checkVoiceActivity()
        checkPoseContinuity()
        try await checkPresentation()
        print("PASS: activity hysteresis, speech-aware blinking, closed-lid expression swaps, listening/gesture priority, silent acknowledgement, and stop cancellation")
    }

    static func checkVoiceActivity() {
        var activity = OSOVoiceActivityDetector()
        // A click must not become speech; steady background noise stays quiet.
        assert(activity.receive(decibels: -20, at: 0) == nil)
        assert(activity.receive(decibels: -65, at: 0.03) == nil)
        for frame in 1 ... 100 {
            assert(activity.receive(decibels: -58, at: Double(frame) / 50) == nil)
        }
        assert(!activity.isSpeaking)
        assert(activity.receive(decibels: -25, at: 2.1) == nil)
        assert(activity.receive(decibels: -25, at: 2.22) == true)
        assert(activity.receive(decibels: -65, at: 2.5) == nil)
        assert(activity.isSpeaking, "Short pauses must retain listening attention")
        assert(activity.receive(decibels: -28, at: 2.55) == nil)
        assert(activity.receive(decibels: -65, at: 3.01) == false)
        assert(activity.receive(decibels: .nan, at: 3.1) == nil)

        var blink = OSOIdleBlinkScheduler()
        blink.scheduleIfNeeded(at: 0, interval: 2)
        blink.observeSpeech(true, at: 1.9)
        assert(!blink.shouldBlink(at: 2.1, phase: .fixating))
        assert(blink.shouldBlink(at: 2.6, phase: .fixating), "Long speech must not suppress blinking")
        blink.observeSpeech(false, at: 2.7)
        assert(blink.shouldBlink(at: 2.7, phase: .fixating))
    }

    static func checkPoseContinuity() {
        let idle = OSOEyePose(emotion: .idle)
        let happy = OSOEyePose(emotion: .happy)
        let angry = OSOEyePose(emotion: .angry)
        let halfway = happy.interpolated(to: angry, progress: 0.5)
        assert(halfway.positive == 0.5 && halfway.angry == 0.5)
        assert(halfway.hearts == 0.5)
        assert(idle.interpolated(to: angry, progress: 0.5).largeHighlight == 0.5)
        assert(halfway.configuration.irisAssemblyOffsets[0].width < 0)
        assert(halfway.interpolated(to: idle, progress: 0) == halfway,
               "Interruptions must begin at the currently rendered pose")
        assert(halfway.interpolated(to: idle, progress: 1) == idle)
        assert(OSOEyeMotionCurve.easeInOut.progress(at: 0) == 0)
        assert(OSOEyeMotionCurve.easeInOut.progress(at: 1) == 1)
        assert(abs(OSOEyeMotionCurve.easeInOut.progress(at: 0.5) - 0.5) < 0.001)
    }

    @MainActor
    static func checkPresentation() async throws {
        var commands: [OSOEmotion] = []
        let eyes = OSOEmotionPresentationController(
            blinkSpec: OSOBlinkMotionSpec(idleInterval: 100 ... 100, closeDuration: 0.1,
                                         closedHoldDuration: 0.015, openDuration: 0.2,
                                         emotionBlinkInterval: 10 ... 10),
            tensionSpec: .angry,
            onEmotionRequested: { commands.append($0) }
        )
        eyes.start()
        eyes.setSpeechActive(true)
        assert(eyes.attentionWeight == 1 && eyes.displayedEmotion == .idle)
        assert(commands.isEmpty && eyes.soundCueID == 0)
        eyes.setAwaitingReaction(true)
        eyes.setSpeechActive(false)
        assert(eyes.attentionWeight == 1)
        eyes.setSpeechActive(true)
        eyes.presentEmotion(.surprised)
        try await Task.sleep(for: .milliseconds(80))
        assert(eyes.displayedEmotion == .idle && eyes.blinkProgress == 1,
               "The old pose must remain until the surprise blink is fully closed")
        try await Task.sleep(for: .milliseconds(100))
        assert(eyes.displayedEmotion == .surprised)
        eyes.presentEmotion(.disappointed)
        assert(eyes.sourcePose.configuration.pupil.layerScale == 0.9,
               "The current expression must remain intact while closing")
        try await Task.sleep(for: .milliseconds(60))
        assert(eyes.displayedEmotion == .surprised)
        try await Task.sleep(for: .milliseconds(300))
        assert(eyes.displayedEmotion == .disappointed && eyes.attentionWeight == 1)
        eyes.presentImmediateEmotion(.angry)
        eyes.setSpeechActive(false)
        eyes.setSpeechActive(true)
        assert(eyes.attentionWeight == 0, "Immediate gestures must keep their gaze priority")
        eyes.stop()
        let stoppedCue = eyes.soundCueID
        try await Task.sleep(for: .milliseconds(400))
        assert(eyes.displayedEmotion == .idle && eyes.attentionWeight == 0 && eyes.socialBlinkProgress == 0)
        assert(eyes.soundCueID == stoppedCue, "Canceled transitions must not publish later")

        // Speech resumes during the delayed receipt cue: no stale acknowledgement.
        eyes.start()
        eyes.setSpeechActive(true)
        eyes.setSpeechActive(false)
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(180))
        assert(eyes.socialBlinkProgress == 0 && eyes.attentionWeight == 1)
        eyes.setSpeechActive(false)
        eyes.presentEmotion(.happy)
        try await Task.sleep(for: .milliseconds(30))
        let beforeInterrupt = eyes.soundCueID
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(350))
        assert(eyes.displayedEmotion == .idle && eyes.soundCueID == beforeInterrupt,
               "An unpublished expression must be canceled by speech without resetting the visible pose")
        eyes.stop()

        // In the quiet slot after the entry blink, a small repeat cue
        // must move the eyes without another sound/command.
        eyes.start()
        eyes.presentEmotion(.happy)
        try await Task.sleep(for: .milliseconds(1850))
        let commandCount = commands.count
        let cue = eyes.soundCueID
        eyes.acknowledgeEmotion(.happy)
        try await Task.sleep(for: .milliseconds(30))
        assert(eyes.socialBlinkProgress > 0, "A repeated emotion must produce an actual small eye cue")
        assert(commands.count == commandCount && eyes.soundCueID == cue)
        eyes.setSpeechActive(true)
        assert(eyes.socialBlinkProgress == 0, "New speech must stop a small acknowledgement")
        eyes.setSpeechActive(false)
        eyes.presentEmotion(.surprised)
        try await Task.sleep(for: .milliseconds(20))
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(350))
        assert(eyes.displayedEmotion == .happy && eyes.soundCueID == cue,
               "Canceling the next expression must preserve the already visible emotion")
        eyes.stop()
        try await Task.sleep(for: .milliseconds(350))
        assert(eyes.socialBlinkProgress == 0 && eyes.displayedEmotion == .idle)
    }
}
