import Combine
import CoreGraphics
import Foundation

@MainActor
final class OSOGreetingInteractionController: ObservableObject {
    let speech = OSOGreetingSpeechController()
    let intelligence = OSOEmotionIntelligenceController()
    @Published private(set) var status = "손 흔들기 + 인사말 대기"
    @Published private(set) var fistStatus = "주먹 휘두르기 대기"
    private var rule = OSOGreetingRule()
    private var fistRule = OSOFistGestureRule()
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
        intelligence.start(onEmotion: onEmotion, currentEmotion: currentEmotion, onAcknowledgement: onAcknowledgement)
        await speech.start(
            onWord: { [weak self] wordTime in
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                guard now >= self.motionProtectedUntil else { return }
                if self.rule.receiveGreetingWord(at: wordTime, observedAt: now) {
                    self.intelligence.protectImmediateEmotion(.greeting, at: now)
                    self.onGreeting?()
                }
                self.updateStatus(at: now)
            },
            onUtterance: { [weak self] text, isFinal, id in
                self?.intelligence.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime,
                                                 isFinal: isFinal, utteranceID: id)
            },
            onTranscriptChanged: { [weak self] in
                self?.intelligence.invalidateSpeech()
            },
            onVoiceActivity: onVoiceActivity
        )
    }

    func receiveHand(_ point: CGPoint?, at time: TimeInterval) {
        guard onGreeting != nil, time >= motionProtectedUntil else { return }
        let previousWave = rule.latestWaveTime
        if rule.receiveHand(point, at: time) {
            intelligence.protectImmediateEmotion(.greeting, at: time)
            onGreeting?()
        } else if let wave = rule.latestWaveTime, wave != previousWave {
            intelligence.receiveGesture("hand waved left and right", at: time)
        }
        updateStatus(at: time)
    }

    func receiveFist(_ hand: OSOHandTrackingTarget.Candidate?, at time: TimeInterval) {
        guard onAngry != nil, time >= motionProtectedUntil else { return }
        intelligence.observeHand(hand.map { $0.isFist ? "closed fist held" : "open or relaxed hand visible" }
                                 ?? "no hand visible", at: time)
        if fistRule.receive(hand, at: time) {
            rule.resetHand()
            fistStatus = "주먹 휘두르기 감지 · Angry 실행"
            intelligence.receiveGesture("confirmed fast fist swing toward camera", at: time, interpret: false)
            intelligence.protectImmediateEmotion(.angry, at: time)
            onAngry?()
        } else {
            let status = hand?.isFist == true ? "주먹 감지 · 움직임 확인 중" : "주먹 휘두르기 대기"
            if fistStatus != status { fistStatus = status }
            if let hand, !hand.isFist, let previousHand {
                let dt = time - previousHand.time
                let distance = hypot(hand.center.x - previousHand.point.x, hand.center.y - previousHand.point.y)
                if dt > 0, dt < 0.25, distance > 0.12, distance / dt > 0.9 {
                    intelligence.receiveGesture("abrupt large movement of a non-fist hand", at: time)
                }
            }
        }
        previousHand = hand.map { ($0.center, time) }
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
        intelligence.resetHand()
        previousHand = nil
        fistStatus = "주먹 휘두르기 대기"
        updateStatus(at: ProcessInfo.processInfo.systemUptime)
    }

    private func updateStatus(at time: TimeInterval) {
        let status = rule.status(at: time)
        if self.status != status { self.status = status }
    }

    func stop() {
        speech.stop()
        intelligence.stop()
        rule.reset()
        fistRule.reset()
        motionProtectedUntil = 0
        onGreeting = nil
        onAngry = nil
        previousHand = nil
        status = "손 흔들기 + 인사말 대기"
        fistStatus = "주먹 휘두르기 대기"
    }
}
