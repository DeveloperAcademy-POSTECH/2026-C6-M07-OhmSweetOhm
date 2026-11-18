import Combine
import Foundation

@main
struct EyeExpressionChecks {
    @MainActor static func main() async throws {
        assert(Emotion.allCases.count == 12)
        for emotion in Emotion.allCases {
            let packet = BinaryProtocolV1.encodeSetEmotion(emotion)
            if emotion.rawValue <= 6 {
                assert(packet == Data([1, 1, emotion.rawValue]))
            } else if emotion == .expectation {
                assert(packet == Data([0x01, 0x01, 0x02]), "Expectation uses Happy motion on v1 firmware")
            } else {
                assert(packet == nil, "Eye-only expressions must not reach v1 firmware")
            }
        }
        assert(BinaryProtocolV1.encodeSetEmotion(.dizzy) == nil)
        assert(CharacterAction.offerHand.rawValue == 10)
        assert(CharacterAction.dizzy.rawValue == 11)
        assert(BinaryProtocolV1.encodeSetAction(.offerHand) == Data([0x01, 0x02, 0x0A]))
        assert(BinaryProtocolV1.encodeSetAction(.dizzy) == Data([0x01, 0x02, 0x0B]))
        assert(BinaryProtocolV1.encodeExpression(.emotion(.dizzy)) == Data([0x01, 0x02, 0x0B]))
        assert(BinaryProtocolV1.encodeExpression(.action(.dizzy)) == Data([0x01, 0x02, 0x0B]))
        assert(BinaryProtocolV1.encodeExpression(.action(.offerHand)) == Data([0x01, 0x02, 0x0A]))
        for emotion in Emotion.allCases where emotion != .dizzy {
            assert(BinaryProtocolV1.encodeExpression(.emotion(emotion)) == BinaryProtocolV1.encodeSetEmotion(emotion))
        }
        assert(BinaryProtocolV1.requestPhoneAttachmentState == Data([0x01, 0x03]))
        assert(BinaryProtocolV1.decodeDeviceMessage(Data([0x01, 0x03, 0x00])) ==
            .phoneAttachment(isAttached: false))
        assert(BinaryProtocolV1.decodeDeviceMessage(Data([0x01, 0x03, 0x01])) ==
            .phoneAttachment(isAttached: true))
        assert(BinaryProtocolV1.decodeDeviceMessage(Data([0x01, 0x03, 0x02])) == nil)
        assert(BinaryProtocolV1.decodeDeviceMessage(Data([0x01, 0x02, 0x0B])) == nil)
        assert(CharacterAction.offerHand.eyeEmotion == .idle)
        assert(CharacterAction.dizzy.eyeEmotion == .dizzy)
        let greeting = EyePose(emotion: .greeting)
        let happy = EyePose(emotion: .happy)
        let expectation = EyePose(emotion: .expectation)
        assert(greeting.positive == 1 && greeting.positiveUpper == 0 && greeting.hearts == 1)
        assert(happy.positive == 1 && happy.positiveUpper == 1 && happy.hearts == 1)
        let happyRender = happy.renderConfiguration()
        assert(happyRender.irisAssemblyScale == greeting.configuration.irisAssemblyScale)
        assert(happyRender.upperLidProgress == 1.05 && happyRender.lowerLidProgress == 1.17)
        assert(happyRender.sparkleOpacity == 1)
        assert(greeting.configuration.heartHighlightFrame.minX > happy.configuration.heartHighlightFrame.minX)
        assert(happyRender.largeHighlightOpacity == 0 && happyRender.heartHighlightOpacity == 1)
        assert(EyeConfiguration.positiveLidOverlays.count == 4)
        assert(expectation.positive == 1 && expectation.positiveUpper == 0 && expectation.hearts == 0)
        assert(expectation.configuration.starHighlightOpacity == 1 && expectation.largeHighlight == 0)
        assert(EyePose(emotion: .dizzy).configuration.dizzyOpacity == 1)
        for emotion in [Emotion.closedDownFast, .closedDownSlow, .closedUp] {
            let closed = EyePose(emotion: emotion)
            assert(closed.closed == 1 && closed.closedUp == (emotion == .closedUp ? 1 : 0))
            let interrupted = happy.interpolated(to: closed, progress: 0.4)
            assert(interrupted.closed == 0.4)
            assert(interrupted.interpolated(to: expectation, progress: 0) == interrupted)
        }
        assert(EyeMotionSpec.spec(for: .closedDownFast).enterDuration < EyeMotionSpec.spec(for: .closedDownSlow).enterDuration)

        let eyes = EmotionPresentationController()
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

        var offerPackets: [CharacterExpressionRequest] = []
        let offerEyes = EmotionPresentationController(onExpressionRequested: { offerPackets.append($0) })
        offerEyes.start()
        offerEyes.presentImmediately(.action(.offerHand))
        try await Task.sleep(for: .milliseconds(250))
        assert(offerEyes.displayedEmotion == .idle && offerPackets == [.action(.offerHand)])
        assert(offerEyes.sourcePose == EyePose(emotion: .idle))

        offerPackets.removeAll()
        offerEyes.presentImmediately(.action(.offerHand))
        offerEyes.presentImmediately(.action(.dizzy))
        try await Task.sleep(for: .milliseconds(350))
        assert(offerEyes.displayedEmotion == .dizzy && offerPackets == [.action(.dizzy)],
               "A superseded action must not reach BLE after a newer generation starts")
        offerEyes.stop()

        // Exercise the same emotion-selection path used by the manual controls.
        var dizzyPackets: [Data] = []
        let dizzyEyes = EmotionPresentationController(onExpressionRequested: {
            if let packet = BinaryProtocolV1.encodeExpression($0) { dizzyPackets.append(packet) }
        })
        dizzyEyes.start()
        dizzyEyes.presentImmediateEmotion(.dizzy)
        try await Task.sleep(for: .milliseconds(350))
        assert(dizzyEyes.displayedEmotion == .dizzy && dizzyPackets == [Data([1, 2, 11])],
               "Selecting Dizzy must send the action packet accepted by firmware")
        dizzyEyes.presentImmediateEmotion(.dizzy, fromHardware: true)
        try await Task.sleep(for: .milliseconds(350))
        assert(dizzyPackets.count == 1, "Hardware-originated reactions must not echo back")
        dizzyEyes.stop()

        var fallPackets: [CharacterExpressionRequest] = []
        var fallVoices: [Emotion] = []
        let fallEyes = EmotionPresentationController(onExpressionRequested: { fallPackets.append($0) })
        fallEyes.onEmotionVoiceRequested = { fallVoices.append($0) }
        fallEyes.start()
        fallEyes.presentFallReaction()
        try await Task.sleep(for: .milliseconds(700))
        assert(fallEyes.displayedEmotion == .dizzy && fallVoices == [.dizzy])
        assert(fallPackets.isEmpty, "Falling plays eyes and voice without BLE")
        try await Task.sleep(for: .seconds(5))
        assert(fallEyes.displayedEmotion != .dizzy)
        assert(fallPackets.isEmpty, "Returning from a fall must not send BLE either")
        fallEyes.stop()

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
        print("PASS: twelve eye expressions, typed actions, semantic commit cancellation, closure speed, interrupted poses, and firmware v1 compatibility")
    }
}
