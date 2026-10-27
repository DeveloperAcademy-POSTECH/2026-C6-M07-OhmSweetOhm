import Combine
import CoreGraphics
import Foundation

@MainActor
final class OSOGreetingInteractionController: ObservableObject {
    let speech = OSOGreetingSpeechController()
    let intelligence = OSOEmotionIntelligenceController(usesHandContext: false)
    @Published private(set) var status = "손동작 + 같은 감정의 발화 대기"
    @Published private(set) var fistStatus = "주먹 휘두르기 대기"
    private var rule = OSOGreetingRule()
    private var fistRule = OSOFistGestureRule()
    private var agreement = OSOEmotionAgreementRule()
    private var speechTime: TimeInterval?
    private var speechAcknowledgement = false
    private var onMatchedEmotion: (@MainActor (OSOEmotion) -> Void)?
    private var onMatchedAcknowledgement: (@MainActor (OSOEmotion) -> Void)?
    private var onGreeting: (@MainActor () -> Void)?
    private var onAngry: (@MainActor () -> Void)?
    private var motionProtectedUntil: TimeInterval = 0
    private var previousHand: (point: CGPoint, time: TimeInterval)?

    func start(
        onGreeting: @escaping @MainActor () -> Void,
        onAngry: @escaping @MainActor () -> Void = {},
        onEmotion: @escaping @MainActor (OSOEmotion) -> Void = { _ in },
        onAcknowledgement: @escaping @MainActor (OSOEmotion) -> Void = { _ in },
        onVoiceActivity: @escaping @MainActor (Bool) -> Void = { _ in },
        currentEmotion: OSOEmotion = .idle
    ) async {
        stop()
        guard !Task.isCancelled else { return }
        self.onGreeting = onGreeting
        self.onAngry = onAngry
        onMatchedEmotion = onEmotion
        onMatchedAcknowledgement = onAcknowledgement
        intelligence.start(onEmotion: { [weak self] emotion in
            self?.receiveSpeechEmotion(emotion)
        }, currentEmotion: currentEmotion, onAcknowledgement: { [weak self] emotion in
            self?.receiveSpeechEmotion(emotion, acknowledgement: true)
        })
        await speech.start(
            onWord: { _ in },
            onUtterance: { [weak self] text, isFinal, id in
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                self.speechTime = now
                self.intelligence.receiveSpeech(text, at: now,
                                                isFinal: isFinal, utteranceID: id)
            },
            onTranscriptChanged: { [weak self] in
                self?.agreement.invalidateSpeech()
                self?.speechTime = nil
                self?.intelligence.invalidateSpeech()
            },
            onVoiceActivity: { [weak self] active in
                guard let self else { return }
                if active {
                    self.agreement.invalidateSpeech()
                    self.speechTime = nil
                }
                self.intelligence.receiveVoiceActivity(active, utteranceID: self.speech.utteranceID)
                onVoiceActivity(active)
            }
        )
    }

    func receiveHand(_ point: CGPoint?, at time: TimeInterval) {
        guard onGreeting != nil, time >= motionProtectedUntil else { return }
        let previousWave = rule.latestWaveTime
        _ = rule.receiveHand(point, at: time)
        if let wave = rule.latestWaveTime, wave != previousWave {
            receiveGestureEmotion(.greeting, at: time)
        }
    }

    func receiveFist(_ hand: OSOHandTrackingTarget.Candidate?, at time: TimeInterval) {
        guard onAngry != nil, time >= motionProtectedUntil else { return }
        intelligence.observeHand(hand.map { $0.isFist ? "closed fist held" : "open or relaxed hand visible" }
                                 ?? "no hand visible", at: time)
        if fistRule.receive(hand, at: time) {
            rule.resetHand()
            fistStatus = "강한 주먹 동작 감지 · angry 발화 일치 대기"
            receiveGestureEmotion(.angry, at: time)
        } else {
            let status = hand?.isFist == true ? "주먹 감지 · 움직임 확인 중" : "주먹 휘두르기 대기"
            if fistStatus != status { fistStatus = status }
            if let hand, !hand.isFist, let previousHand {
                let dt = time - previousHand.time
                let distance = hypot(hand.center.x - previousHand.point.x, hand.center.y - previousHand.point.y)
                if dt > 0, dt < 0.25, distance > 0.12, distance / dt > 0.9 {
                    receiveGestureEmotion(.surprised, at: time)
                }
            }
        }
        previousHand = hand.map { ($0.center, time) }
    }

    private func receiveGestureEmotion(_ emotion: OSOEmotion, at time: TimeInterval) {
        if let matched = agreement.receiveGesture(emotion, at: time) {
            applyMatchedEmotion(matched, at: time, acknowledgement: speechAcknowledgement)
        } else {
            status = "손동작: \(emotion.modelName) · 같은 감정의 발화 대기"
        }
    }

    private func receiveSpeechEmotion(_ emotion: OSOEmotion, acknowledgement: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= motionProtectedUntil, let speechTime else { return }
        speechAcknowledgement = acknowledgement
        if let matched = agreement.receiveSpeech(emotion, spokenAt: speechTime) {
            applyMatchedEmotion(matched, at: now, acknowledgement: acknowledgement)
        } else {
            status = "발화: \(emotion.modelName) · 같은 감정의 손동작 대기"
        }
    }

    private func applyMatchedEmotion(_ emotion: OSOEmotion, at time: TimeInterval, acknowledgement: Bool = false) {
        speechAcknowledgement = false
        intelligence.protectImmediateEmotion(emotion, at: time)
        status = "손동작 + 발화 일치 · \(emotion.modelName)"
        if acknowledgement {
            onMatchedAcknowledgement?(emotion)
        } else if emotion == .greeting {
            onGreeting?()
        } else if emotion == .angry {
            onAngry?()
        } else {
            onMatchedEmotion?(emotion)
        }
    }

    /// Camera motion during a phone shake must not become a wave/fist reaction.
    func receiveDeviceShake(at time: TimeInterval) {
        motionProtectedUntil = time + OSOShakeDetector.reactionProtection
        rule.reset()
        resetHand()
        intelligence.protectImmediateEmotion(.dizzy, at: time, duration: OSOShakeDetector.reactionProtection)
    }

    func resetHand() {
        rule.resetHand()
        fistRule.resetHand()
        agreement.reset()
        speechTime = nil
        speechAcknowledgement = false
        intelligence.resetHand()
        previousHand = nil
        fistStatus = "주먹 휘두르기 대기"
        status = "손동작 + 같은 감정의 발화 대기"
    }

    func stop() {
        speech.stop()
        intelligence.stop()
        rule.reset()
        fistRule.reset()
        agreement.reset()
        speechTime = nil
        speechAcknowledgement = false
        onMatchedEmotion = nil
        onMatchedAcknowledgement = nil
        motionProtectedUntil = 0
        onGreeting = nil
        onAngry = nil
        previousHand = nil
        status = "손동작 + 같은 감정의 발화 대기"
        fistStatus = "주먹 휘두르기 대기"
    }
}
