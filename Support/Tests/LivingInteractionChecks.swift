import Combine
import CoreGraphics
import Foundation

@main
struct LivingInteractionChecks {
    @MainActor static func main() async throws {
        checkAutonomousGaze()
        checkVocalizationPolicy()
        try checkSharedTimelines()
        checkBlinkProfiles()
        try await checkPresentationPriority()
        print("PASS: autonomous gaze, input priority, vocal cooldown/intensity, eye/firmware timelines, blink profiles, waiting cues and canceled physical commands")
    }

    static func checkAutonomousGaze() {
        var gaze = OSOGazeMotion(idleInterval: 4 ... 4, fixationInterval: 9 ... 9)
        assert(gaze.advance(to: 0) == .zero)
        assert(gaze.advance(to: 3.9) == .zero, "Idle behavior must leave quiet pauses")
        _ = gaze.advance(to: 4)
        let glance = gaze.advance(to: 4.2)
        assert(abs(glance.width) <= 24 && abs(glance.height) <= 10 && glance != .zero)
        assert(gaze.phase == .searching, "A spontaneous glance must not pretend a hand was detected")
        gaze.receive(CGSize(width: 80, height: 20), at: 4.21)
        _ = gaze.advance(to: 4.32)
        assert(gaze.offset == CGSize(width: 80, height: 20) && gaze.phase == .fixating,
               "A new hand must immediately interrupt the autonomous glance")
        _ = gaze.advance(to: 5.3)
        _ = gaze.advance(to: 5.9)
        assert(gaze.phase == .searching && gaze.offset == .zero)

        gaze.reset()
        for frame in 0 ... 1200 {
            _ = gaze.advance(to: Double(frame) / 60, allowsAutonomousMotion: false)
            assert(gaze.offset == .zero, "Listening, reactions and Reduce Motion disable idle scanning")
        }

        gaze.reset()
        var hasLookedAway = false
        for frame in 0 ... 720 {
            let time = Double(frame) / 60
            if frame % 4 == 0 { gaze.receive(CGSize(width: 50, height: 10), at: time) }
            _ = gaze.advance(to: time)
            if time > 9.5, abs(gaze.offset.width - 50) + abs(gaze.offset.height - 10) > 0.01 {
                hasLookedAway = true
            }
        }
        assert(hasLookedAway, "A stationary target may briefly lose exclusive attention")
        for frame in 1 ... 36 {
            let time = 12 + Double(frame) / 60
            if frame % 4 == 1 { gaze.receive(CGSize(width: -70, height: 0), at: time) }
            _ = gaze.advance(to: time)
        }
        assert(gaze.offset.width < -65, "Fresh movement must regain attention without prolonged lag")
    }

    static func checkVocalizationPolicy() {
        var voice = OSOVocalizationPolicy()
        let first = voice.cue(for: .happy, at: 0, speechIsActive: false)!
        assert(voice.cue(for: .happy, at: 0, speechIsActive: true) == nil)
        assert(voice.cue(for: .idle, at: 0, speechIsActive: false) == nil)
        voice.didPlay(.happy, at: 0)
        assert(voice.cue(for: .angry, at: 1, speechIsActive: false) == nil)
        assert(voice.cue(for: .happy, at: 7.99, speechIsActive: false) == nil)
        let repeatCue = voice.cue(for: .happy, at: 8, speechIsActive: false)!
        assert(first.resource != repeatCue.resource && repeatCue.volume < first.volume)
        assert(voice.cue(for: .happy, at: 8, speechIsActive: false)!.resource == repeatCue.resource,
               "Failed/skipped playback must not consume a take or cooldown")
        voice.didPlay(.happy, at: 8)
        assert(voice.cue(for: .happy, at: 34, speechIsActive: false)!.volume == first.volume)
    }

    static func checkBlinkProfiles() {
        let base = OSOBlinkMotionSpec.standard
        let focused = base.adjusted(for: .attentive)
        let sleepy = base.adjusted(for: .sleepy)
        assert(base.closeDuration < base.openDuration)
        assert(focused.idleInterval.lowerBound > base.idleInterval.lowerBound)
        assert(sleepy.closeDuration > base.closeDuration && sleepy.openDuration > base.openDuration)
        assert(sleepy.closedHoldDuration == base.closedHoldDuration, "Preserve visible full closure")
    }

    static func checkSharedTimelines() throws {
        let header = try String(contentsOfFile: "Firmware/CharacterMotion/include/core/CharacterMotionTiming.h", encoding: .utf8)
        for emotion in [OSOEmotion.greeting, .happy, .surprised, .questioned, .disappointed, .angry] {
            let spec = OSOEyeMotionSpec.spec(for: emotion)
            guard case let .blinkSwap(entry) = spec.enterTransitionStyle else { fatalError() }
            let regex = try NSRegularExpression(pattern: "constexpr Beat " + emotion.modelName + #"\[\] = \{([\s\S]*?)\};"#)
            let range = NSRange(header.startIndex..., in: header)
            let match = regex.firstMatch(in: header, range: range)!
            let body = String(header[Range(match.range(at: 1), in: header)!])
            let numbers = body.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
            let firmwareDuration = numbers.reduce(0, +) / 1000
            assert(abs(firmwareDuration - (spec.totalDuration - entry.closeDuration - entry.closedHoldDuration)) < 0.001,
                   "Physical and eye timelines drifted for \(emotion)")
            assert(numbers.suffix(2).first == 455, "Neutral return shares the eye exit beat")
        }
    }

    @MainActor static func checkPresentationPriority() async throws {
        var commands: [OSOEmotion] = []
        let eyes = OSOEmotionPresentationController(onEmotionRequested: { commands.append($0) })
        eyes.start()
        eyes.presentEmotion(.disappointed)
        try await Task.sleep(for: .milliseconds(30))
        assert(commands.isEmpty && eyes.isReacting)
        eyes.setSpeechActive(true)
        try await Task.sleep(for: .milliseconds(400))
        assert(commands.isEmpty && eyes.displayedEmotion == .idle && !eyes.isReacting,
               "An interrupted unpublished emotion must not move hardware")

        eyes.setAwaitingReaction(true)
        eyes.observeListeningTranscript("오늘 발표했어", isFinal: true)
        eyes.setSpeechActive(false)
        let soundCount = eyes.soundCueID
        var sawWaitingCue = false
        let observer = eyes.$listeningNodOffset.sink { if $0 > 0 { sawWaitingCue = true } }
        try await Task.sleep(for: .milliseconds(5500))
        assert(eyes.attentionWeight == 1 && eyes.awaitingReaction,
               "Attention must last until the pending decision completes")
        assert(sawWaitingCue && commands.isEmpty && eyes.soundCueID == soundCount,
               "Waiting cues must remain silent and local")
        observer.cancel()
        eyes.setAwaitingReaction(false)
        try await Task.sleep(for: .milliseconds(1900))
        assert(eyes.attentionWeight == 0)
        eyes.presentEmotion(.happy)
        try await Task.sleep(for: .milliseconds(50))
        assert(commands.isEmpty)
        try await Task.sleep(for: .milliseconds(450))
        assert(commands == [.happy] && eyes.displayedEmotion == .happy)
        eyes.stop()
        let finalCount = eyes.soundCueID
        try await Task.sleep(for: .milliseconds(300))
        assert(!eyes.isReacting && !eyes.speechIsActive && !eyes.awaitingReaction)
        assert(eyes.soundCueID == finalCount && eyes.socialBlinkProgress == 0)
    }
}
