import Combine
import CoreGraphics
import Foundation

@MainActor
final class GreetingInteractionController: ObservableObject {
    let speech = GreetingSpeechController()
    let intelligence: EmotionIntelligenceController
    @Published private(set) var status = "발화 반응 대기"
    @Published private(set) var fistStatus = "주먹 휘두르기 대기"
    private var fistRule = FistGestureRule()
    private var onSpeechEmotion: (@MainActor (Emotion) -> Void)?
    private var onSpeechAcknowledgement: (@MainActor (Emotion) -> Void)?
    private var onGreeting: (@MainActor () -> Void)?
    private var onAngry: (@MainActor () -> Void)?
    private var onWink: (@MainActor () -> Void)?
    private let petName: () -> String
    private var lastNameSpeechID: UInt64?
    private var lastWinkSpeechID: UInt64?
    private var lastWinkRequestCount = 0
    private var motionProtectedUntil: TimeInterval = 0

    init(intelligence: EmotionIntelligenceController? = nil,
         petName: @escaping () -> String = { AppPreferences.petName() }) {
        self.petName = petName
        if let intelligence {
            self.intelligence = intelligence
        } else {
            self.intelligence = EmotionIntelligenceController(usesHandContext: false, usesListeningReactions: true)
        }
    }

    func start(
        onGreeting: @escaping @MainActor () -> Void,
        onAngry: @escaping @MainActor () -> Void = {},
        onWink: @escaping @MainActor () -> Void = {},
        onEmotion: @escaping @MainActor (Emotion) -> Void = { _ in },
        onAcknowledgement: @escaping @MainActor (Emotion) -> Void = { _ in },
        onVoiceActivity: @escaping @MainActor (Bool) -> Void = { _ in },
        onListeningTranscript: @escaping @MainActor (String, Bool) -> Void = { _, _ in },
        onListeningInvalidated: @escaping @MainActor () -> Void = {},
        onListeningReaction: @escaping @MainActor (ListeningDecision) -> Void = { _ in },
        currentEmotion: Emotion = .idle
    ) async {
        stop()
        guard !Task.isCancelled else { return }
        self.onGreeting = onGreeting
        self.onAngry = onAngry
        self.onWink = onWink
        onSpeechEmotion = onEmotion
        onSpeechAcknowledgement = onAcknowledgement
        intelligence.start(onEmotion: { [weak self] emotion in
            self?.receiveSpeechEmotion(emotion)
        }, currentEmotion: currentEmotion, onAcknowledgement: { [weak self] emotion in
            self?.receiveSpeechEmotion(emotion, acknowledgement: true)
        }, onListeningReaction: { [weak self] decision in
            guard let self, ProcessInfo.processInfo.systemUptime >= self.motionProtectedUntil else { return }
            self.status = "일상 이야기 경청 · \(decision.intent.rawValue)"
            onListeningReaction(decision)
        })
        await speech.start(
            onWord: { _ in },
            onUtterance: { [weak self] text, isFinal, id in
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                onListeningTranscript(text, isFinal)
                if self.receiveNameCall(text, id: id, at: now) { return }
                let winkCount = SpeechPhrasePolicy.winkRequestCount(text)
                if winkCount > 0 {
                    guard now >= self.motionProtectedUntil else { return }
                    if self.lastWinkSpeechID != id {
                        self.lastWinkSpeechID = id
                        self.lastWinkRequestCount = 0
                    }
                    let newRequests = winkCount - self.lastWinkRequestCount
                    guard newRequests > 0 else {
                        LatencyAudit.record("wink_duplicate", utterance: id)
                        return
                    }
                    self.lastWinkRequestCount = winkCount
                    self.intelligence.invalidateSpeech(reason: "윙크 요청 · 이전 판단 취소")
                    self.status = "발화 반응 · 윙크"
                    for _ in 0..<newRequests {
                        LatencyAudit.record("wink_forwarded", utterance: id)
                        self.onWink?()
                    }
                    return
                }
                self.intelligence.receiveSpeech(text, at: now,
                                                isFinal: isFinal, utteranceID: id)
            },
            onTranscriptChanged: { [weak self] text, id in
                guard let self else { return }
                // Pending eye feedback must see revisions before the debounced
                // utterance callback, so an obsolete queued reaction cannot leak.
                onListeningTranscript(text, false)
                if self.receiveNameCall(text, id: id, at: ProcessInfo.processInfo.systemUptime) { return }
                // This local command does not need a semantic model request.
                guard !SpeechPhrasePolicy.isWinkRequest(text) else { return }
                // Greetings use raw partial recognition, without the 250-ms
                // utterance debounce or an external request. Intelligence consumes
                // each utterance once and cancels older pending judgments.
                if SpeechPhrasePolicy.isImmediateGreeting(text) {
                    guard ProcessInfo.processInfo.systemUptime >= self.motionProtectedUntil else { return }
                    self.intelligence.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime,
                                                    isFinal: false, utteranceID: id)
                    return
                }
                if self.intelligence.observeListeningTranscript(text, utteranceID: id,
                                                                at: ProcessInfo.processInfo.systemUptime) {
                    onListeningInvalidated()
                }
            },
            onVoiceActivity: { [weak self] active in
                guard let self else { return }
                onVoiceActivity(active)
                self.intelligence.receiveVoiceActivity(active, utteranceID: self.speech.utteranceID)
            }
        )
    }

    private func receiveNameCall(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        guard PetNameRule.isCall(text, name: petName()) else { return false }
        guard time >= motionProtectedUntil, lastNameSpeechID != id else { return true }
        lastNameSpeechID = id
        intelligence.protectImmediateEmotion(.happy, at: time)
        receiveSpeechEmotion(.happy)
        return true
    }

    func receiveFist(_ hand: HandTrackingTarget.Candidate?, at time: TimeInterval) {
        guard onAngry != nil, time >= motionProtectedUntil else { return }
        if fistRule.receive(hand, at: time) {
            // The sole hand-only expression: a confirmed forceful fist movement.
            // Its cooldown and camera-noise rejection remain in the detector.
            motionProtectedUntil = time + 2
            intelligence.protectImmediateEmotion(.angry, at: time)
            fistStatus = "강한 주먹 동작 감지 · Angry"
            status = "손동작 반응 · angry"
            onAngry?()
        } else {
            let status = hand?.isFist == true ? "주먹 감지 · 움직임 확인 중" : "주먹 휘두르기 대기"
            if fistStatus != status { fistStatus = status }
        }
    }

    private func receiveSpeechEmotion(_ emotion: Emotion, acknowledgement: Bool = false) {
        guard ProcessInfo.processInfo.systemUptime >= motionProtectedUntil, emotion != .idle else { return }
        status = "발화 반응 · \(emotion.modelName)"
        if acknowledgement {
            onSpeechAcknowledgement?(emotion)
        } else if emotion == .greeting {
            onGreeting?()
        } else if emotion == .angry {
            onAngry?()
        } else {
            onSpeechEmotion?(emotion)
        }
    }

    /// Camera motion during a phone shake must not become a wave/fist reaction.
    func receiveDeviceShake(at time: TimeInterval) {
        motionProtectedUntil = time + ShakeDetector.reactionProtection
        resetHand()
        intelligence.protectImmediateEmotion(.dizzy, at: time, duration: ShakeDetector.reactionProtection)
    }

    func resetHand() {
        fistRule.resetHand()
        intelligence.resetHand()
        fistStatus = "주먹 휘두르기 대기"
        status = "발화 반응 대기"
    }

    func stop() {
        speech.stop()
        intelligence.stop()
        fistRule.reset()
        onSpeechEmotion = nil
        onSpeechAcknowledgement = nil
        motionProtectedUntil = 0
        onGreeting = nil
        onAngry = nil
        onWink = nil
        lastNameSpeechID = nil
        lastWinkSpeechID = nil
        lastWinkRequestCount = 0
        status = "발화 반응 대기"
        fistStatus = "주먹 휘두르기 대기"
    }
}
