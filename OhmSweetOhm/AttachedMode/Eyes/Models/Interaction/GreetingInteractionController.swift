// GreetingInteractionController.swift
// 음성·손동작·흔들기 입력을 실제 표정 요청으로 연결하는 조정자입니다.
// 두 손 + 놀래키기 발화, 이름 호출, 손/윙크 요청을 로컬 처리하고 나머지는 감정 판단에 전달합니다.
// @MainActor는 상태 변경을 메인 실행 영역에 모으고, weak self는 저장된 콜백이 이 객체를 계속 붙잡지 않도록 합니다.
// 화면 종료 시 stop()으로 듣기·판단과 중복 방지 기록을 함께 정리합니다.

import Combine
import CoreGraphics
import Foundation

@MainActor
final class GreetingInteractionController: ObservableObject {
    let speech = GreetingSpeechController()
    let intelligence: EmotionIntelligenceController
    @Published private(set) var status = "발화 반응 대기"
    @Published private(set) var fistStatus = "주먹 휘두르기 대기"
    private var surpriseRule = SurpriseGestureRule()
    private var onSurprised: (@MainActor () -> Void)?
    private var fistRule = FistGestureRule()
    private var onOfferhand: (@MainActor () -> Void)?
    private var onSpeechEmotion: (@MainActor (Emotion) -> Void)?
    private var onSpeechAcknowledgement: (@MainActor (Emotion) -> Void)?
    private var onGreeting: (@MainActor () -> Void)?
    private var onAngry: (@MainActor () -> Void)?
    private var onWink: (@MainActor () -> Void)?
    private let petName: () -> String
    private var nameCallDetector = NameCallDetector()
    private var nameCallEmotion: Emotion = .happy
    private var canReactToName: () -> Bool = { true }
    private var onNameCall: (@MainActor (String, UInt64) -> Void)?
    private var lastOfferhandSpeechID: UInt64?
    private var lastWinkSpeechID: UInt64?
    private var lastWinkRequestCount = 0
    private var motionProtectedUntil: TimeInterval = 0
    private var onSeed: (@MainActor (SeedEvent) -> Void)?
    private var seedSessionID = UUID()
    private var speechDates: [UInt64: Date] = [:]
    private var speechTexts: [UInt64: String] = [:]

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
        onOfferhand: @escaping @MainActor () -> Void = {},
        onSurprised: @escaping @MainActor () -> Void = {},
        onWink: @escaping @MainActor () -> Void = {},
        onEmotion: @escaping @MainActor (Emotion) -> Void = { _ in },
        canReactToName: @escaping () -> Bool = { true },
        onNameCall: (@MainActor (String, UInt64) -> Void)? = nil,
        nameCallEmotion: Emotion = .happy,
        onAcknowledgement: @escaping @MainActor (Emotion) -> Void = { _ in },
        onVoiceActivity: @escaping @MainActor (Bool) -> Void = { _ in },
        onVoiceScale: @escaping @MainActor (Double) -> Void = { _ in },
        onListeningTranscript: @escaping @MainActor (String, Bool) -> Void = { _, _ in },
        onDiaryTranscript: @escaping @MainActor (String, Bool, UInt64) -> Void = { _, _, _ in },
        consumeImmediateSpeech: @escaping @MainActor (String, Bool, UInt64) -> Bool = { _, _, _ in false },
        consumeWishSpeech: @escaping @MainActor (String, Bool, UInt64) -> Bool = { _, _, _ in false },
        consumeTutorialSpeech: @escaping @MainActor (String, Bool, UInt64) -> Bool = { _, _, _ in false },
        onListeningInvalidated: @escaping @MainActor () -> Void = {},
        onListeningReaction: @escaping @MainActor (ListeningDecision) -> Void = { _ in },
        onSeed: @escaping @MainActor (SeedEvent) -> Void = { _ in },
        currentEmotion: Emotion = .idle
    ) async {
        stop()
        guard !Task.isCancelled else { return }
        self.onSeed = onSeed
        seedSessionID = UUID()
        self.onGreeting = onGreeting
        self.onAngry = onAngry
        self.onOfferhand = onOfferhand
        self.onWink = onWink
        self.onSurprised = onSurprised
        onSpeechEmotion = onEmotion
        self.canReactToName = canReactToName
        self.onNameCall = onNameCall
        self.nameCallEmotion = nameCallEmotion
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
        intelligence.onAcceptedStory = { [weak self] id, emotion, evidence in
            guard let self, let date = self.speechDates[id] else { return }
            self.onSeed?(SeedEvent(eventID: self.speechEventID(id), evidence: evidence,
                                  emotion: emotion, occurredAt: date, source: .story,
                                  utterance: self.speechTexts[id]))
        }
        await speech.start(
            onWord: { _ in },
            onUtterance: { [weak self] text, isFinal, id in
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                onListeningTranscript(text, isFinal)
                if consumeImmediateSpeech(text, isFinal, id) { return }
                if self.receiveNameCall(text, id: id, at: now) {
                    if isFinal { self.recordFinalUtterance(text, id: id, at: now) }
                    return
                }
                if consumeWishSpeech(text, isFinal, id) { return }
                if consumeTutorialSpeech(text, isFinal, id) { return }
                self.handleUtterance(text, isFinal: isFinal, id: id, at: now)
            },
            onTranscriptChanged: { [weak self] text, id in
                guard let self else { return }
                // Pending eye feedback must see revisions before the debounced
                // utterance callback, so an obsolete queued reaction cannot leak.
                onListeningTranscript(text, false)
                if consumeImmediateSpeech(text, false, id) { return }
                if self.receiveNameCall(text, id: id, at: ProcessInfo.processInfo.systemUptime) { return }
                if consumeWishSpeech(text, false, id) { return }
                if consumeTutorialSpeech(text, false, id) { return }
                self.handleTranscriptChange(text, id: id, onInvalidated: onListeningInvalidated)
            },
            onVoiceActivity: { [weak self] active in
                guard let self else { return }
                onVoiceActivity(active)
                self.intelligence.receiveVoiceActivity(active, utteranceID: self.speech.utteranceID)
            },
            onVoiceScale: onVoiceScale,
            onDiaryTranscript: onDiaryTranscript
        )
    }

    // 복합 놀래키기와 명시적인 요청을 일반 감정 판단보다 먼저 처리합니다.
    private func handleUtterance(_ text: String, isFinal: Bool, id: UInt64, at time: TimeInterval) {
        if isFinal { recordFinalUtterance(text, id: id, at: time) }
        if receiveScare(text, id: id, at: time) { return }
        if SpeechPhrasePolicy.isOfferhandRequest(text) {
            // A partial “손” can still become “손님”; execute a spoken command only after commitment.
            if !isFinal { return }
            if receiveOfferhandRequest(text, id: id, at: time) { return }
        }
        if receiveWinkRequest(text, id: id, at: time) {
            return
        }
        intelligence.receiveSpeech(text, at: time, isFinal: isFinal, utteranceID: id,
                                   captureTiming: speech.captureTiming)
    }

    // 실시간 결과에서는 놀래키기·이름·인사를 먼저 처리합니다.
    private func handleTranscriptChange(_ text: String, id: UInt64, onInvalidated: () -> Void) {
        if receiveScare(text, id: id, at: ProcessInfo.processInfo.systemUptime) { return }
        if SpeechPhrasePolicy.isOfferhandRequest(text) || SpeechPhrasePolicy.isWinkRequest(text) {
            return
        }
        if SpeechPhrasePolicy.isImmediateGreeting(text) {
            guard ProcessInfo.processInfo.systemUptime >= motionProtectedUntil else { return }
            intelligence.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime,
                                       isFinal: false, utteranceID: id)
            return
        }
        let invalidatesPreviousReaction = intelligence.observeListeningTranscript(
            text, utteranceID: id, at: ProcessInfo.processInfo.systemUptime)
        if invalidatesPreviousReaction {
            onInvalidated()
        }
    }

    private func receiveScare(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        guard SurpriseGestureRule.isScarePhrase(text) else {
            surpriseRule.invalidateSpeech(id: id)
            return false
        }
        guard time >= motionProtectedUntil else { return true }
        if surpriseRule.receiveSpeech(text, id: id, at: time) { triggerSurprise(at: time) }
        return true
    }

    func receiveRaisedHands(_ hands: [HandTrackingTarget.Candidate], face: CGPoint?, at time: TimeInterval) {
        guard time >= motionProtectedUntil else { surpriseRule.resetHand(); return }
        if surpriseRule.receiveHands(hands, face: face, at: time) { triggerSurprise(at: time) }
    }

    /// The tutorial accepts any prank without changing the normal gesture rules.
    func protectOnboardingSurprise() {
        let time = ProcessInfo.processInfo.systemUptime
        motionProtectedUntil = time + 2
        resetHand()
        intelligence.invalidateSpeech(reason: "온보딩 장난 · 이전 판단 취소")
        intelligence.protectImmediateEmotion(.surprised, at: time)
    }

    private func triggerSurprise(at time: TimeInterval) {
        motionProtectedUntil = time + 2
        fistRule.resetHand()
        intelligence.invalidateSpeech(reason: "두 손과 놀래키는 발화 · 이전 판단 취소")
        intelligence.protectImmediateEmotion(.surprised, at: time)
        status = "두 손 + 워! · surprised"
        onSurprised?()
    }

    private func receiveOfferhandRequest(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        guard SpeechPhrasePolicy.isOfferhandRequest(text) else { return false }
        guard time >= motionProtectedUntil, lastOfferhandSpeechID != id else { return true }
        lastOfferhandSpeechID = id
        intelligence.invalidateSpeech(reason: "손 요청 · 이전 판단 취소")
        triggerOfferhand(at: time)
        return true
    }

    private func triggerOfferhand(at time: TimeInterval) {
        motionProtectedUntil = time + 2.7
        fistRule.resetHand()
        intelligence.protectImmediateExpression(.action(.offerHand), at: time, duration: 2.7)
        status = "로컬 반응 · Offerhand"
        onOfferhand?()
    }

    // true는 이미 처리했거나 중복/보호 시간 때문에 소비한 요청이라는 뜻입니다.
    private func receiveWinkRequest(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        let requestCount = SpeechPhrasePolicy.winkRequestCount(text)
        guard requestCount > 0 else { return false }
        guard time >= motionProtectedUntil else { return true }

        if lastWinkSpeechID != id {
            lastWinkSpeechID = id
            lastWinkRequestCount = 0
        }
        let newRequests = requestCount - lastWinkRequestCount
        guard newRequests > 0 else {
            LatencyAudit.record("wink_duplicate", utterance: id)
            return true
        }
        lastWinkRequestCount = requestCount
        intelligence.invalidateSpeech(reason: "윙크 요청 · 이전 판단 취소")
        status = "발화 반응 · 윙크"
        for _ in 0..<newRequests {
            LatencyAudit.record("wink_forwarded", utterance: id)
            onWink?()
        }
        return true
    }

    func protectImmediateSpeechEmotion(_ emotion: Emotion) {
        intelligence.protectImmediateEmotion(emotion, at: ProcessInfo.processInfo.systemUptime)
    }

    private func receiveNameCall(_ text: String, id: UInt64, at time: TimeInterval) -> Bool {
        guard canReactToName(), NameCallRecognition.matches(text, name: petName()) else { return false }
        guard time >= motionProtectedUntil else { return true }
        guard nameCallDetector.receive(text, utteranceID: id, name: petName()) else { return true }
        LatencyAudit.record("name_call_recognized", utterance: id)
        intelligence.protectImmediateEmotion(nameCallEmotion, at: time)
        status = "이름 호출 · \(nameCallEmotion)"
        if let onNameCall {
            onNameCall(text, id)
        } else {
            receiveSpeechEmotion(nameCallEmotion)
        }
        LatencyAudit.record("name_call_forwarded", utterance: id)
        return true
    }

    func receiveFist(_ hand: HandTrackingTarget.Candidate?, at time: TimeInterval) {
        // Keep observing the pose; the detector allows another local reaction every three seconds.
        guard onAngry != nil, time >= motionProtectedUntil else { return }
        // Showing a palm never requests Offerhand. Only the spoken command does.
        if fistRule.receive(hand, at: time) {
            recordGesture(.fist, emotion: .angry)
            // A confirmed forceful fist movement.
            // Its cooldown and camera-noise rejection remain in the detector.
            motionProtectedUntil = time + 2
            intelligence.protectImmediateEmotion(.angry, at: time)
            fistStatus = "강한 주먹 동작 감지 · Angry"
            status = "손동작 반응 · angry"
            onAngry?()
        } else {
            let nextStatus: String
            if hand?.isFist == true {
                nextStatus = "주먹 감지 · 움직임 확인 중"
            } else {
                nextStatus = "주먹 휘두르기 대기"
            }
            if fistStatus != nextStatus {
                fistStatus = nextStatus
            }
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

    /// Camera motion during a fall must not become a wave/fist reaction.
    func receiveDeviceFall(at time: TimeInterval) {
        motionProtectedUntil = time + ShakeDetector.reactionProtection
        resetHand()
        intelligence.protectImmediateExpression(
            .action(.dizzy),
            at: time,
            duration: ShakeDetector.reactionProtection
        )
    }

    func receiveCameraCovered(at time: TimeInterval) {
        resetHand()
        motionProtectedUntil = time + 2
        intelligence.invalidateSpeech(reason: "카메라 가림 · 이전 판단 취소")
        intelligence.protectImmediateEmotion(.questioned, at: time)
        status = "카메라 90% 이상 가림 · questioned"
    }

    func resetHand() {
        surpriseRule.resetHand()
        fistRule.resetHand()
        intelligence.resetHand()
        fistStatus = "주먹 휘두르기 대기"
        status = "발화 반응 대기"
    }

    func finishForDiary() async { await speech.finishForDiary() }

    func stop() {
        speech.stop()
        intelligence.stop()
        fistRule.reset()
        surpriseRule = SurpriseGestureRule()
        onSurprised = nil
        onSpeechEmotion = nil
        onSpeechAcknowledgement = nil
        motionProtectedUntil = 0
        onGreeting = nil
        onAngry = nil
        onOfferhand = nil
        onWink = nil
        nameCallDetector = NameCallDetector()
        canReactToName = { true }
        onNameCall = nil
        lastOfferhandSpeechID = nil
        lastWinkSpeechID = nil
        lastWinkRequestCount = 0
        onSeed = nil
        intelligence.onAcceptedStory = nil
        speechDates.removeAll()
        speechTexts.removeAll()
        status = "발화 반응 대기"
        fistStatus = "주먹 휘두르기 대기"
    }

    private func speechEventID(_ id: UInt64) -> String {
        "\(seedSessionID.uuidString)/speech/\(id)"
    }

    private func recordFinalUtterance(_ text: String, id: UInt64, at time: TimeInterval) {
        speechTexts[id] = text
        if speechDates[id] == nil {
            let capturedAt = speech.captureTiming.startedAt ?? time
            speechDates[id] = Date().addingTimeInterval(capturedAt - ProcessInfo.processInfo.systemUptime)
            for old in speechDates.keys.sorted().dropLast(32) {
                speechDates.removeValue(forKey: old)
                speechTexts.removeValue(forKey: old)
            }
        }
        // Inventory counts finalized requests independently of expression cooldowns.
        recordSpeechInteraction(text, id: id)
    }

    private func recordSpeechInteraction(_ text: String, id: UInt64) {
        guard let date = speechDates[id] else { return }
        let source: SeedSource
        if PetNameRule.isCall(text, name: petName()) {
            source = .nameCall
        } else if SpeechPhrasePolicy.isOfferhandRequest(text) {
            source = .offerHand
        } else if SpeechPhrasePolicy.isWinkRequest(text) {
            source = .wink
        } else { return }

        // The same final callback reuses its ID; separate "손" utterances don't.
        onSeed?(SeedEvent(eventID: speechEventID(id), evidence: text, emotion: .happy,
                          occurredAt: date, source: source, utterance: text))
    }

    private func recordGesture(_ source: SeedSource, emotion: Emotion) {
        onSeed?(SeedEvent(eventID: UUID().uuidString, evidence: nil, emotion: emotion,
                          occurredAt: .now, source: source))
    }
}
