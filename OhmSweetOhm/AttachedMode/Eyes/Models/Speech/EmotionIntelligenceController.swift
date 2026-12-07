// EmotionIntelligenceController.swift
// 음성 인식 내용과 로컬 감정 규칙을 표정 요청으로 연결합니다.
// 로컬 모드와 Apple Intelligence 모드가 같은 최신성·표정 적용 검사를 사용합니다. 판단 함수는 테스트에서도 교체할 수 있습니다.
// 이름·손동작 등 직접 반응이 우선하며, 취소·발화 수정·회차 번호 검사를 지켜야 과거 판단이 새 표정을 덮어쓰지 않습니다.
// @Published는 화면이 관찰하는 상태이고, Task는 취소할 수 있는 비동기 작업입니다.

import Combine
import Foundation

/// In-memory request metadata only. No recognized speech, credentials or body text.
nonisolated struct EmotionDiagnosticTrace: Identifiable {
    enum Phase: String {
        case queued = "요청 처리 대기열"
        case preparing = "요청 준비 / 응답 해석"
        case throttle = "최소 호출 간격 대기"
        case transport = "판단 응답 대기"
        case speech = "AI 응답 수신 · 발화 확정 대기"
        case expression = "표정 전환 간격 대기"
        case finished = "종료"
    }
    let id: UInt64
    let input: String
    let createdAt: TimeInterval
    let date = Date()
    var phase: Phase = .queued
    var phaseStartedAt: TimeInterval
    var durations: [Phase: TimeInterval] = [:]
    var events: [String] = []
    var http: Int?
    var networkDetails: [String] = []
    var transportError: Int?
    var finishedAt: TimeInterval?
    var outcome: String?
    var feedbackTiming: ListeningFeedbackTiming?

    init(id: UInt64, input: String, at time: TimeInterval, decisionLifetime: TimeInterval = EmotionTiming.decisionLifetime) {
        self.id = id
        self.input = input
        createdAt = time
        phaseStartedAt = time
        events = ["+0.00s · \(input) 접수 · 판단 유효 시간 \(Int(decisionLifetime))초"]
    }

    mutating func record(_ message: String, phase next: Phase? = nil, at time: TimeInterval) {
        guard finishedAt == nil else { return }
        if let next, next != phase {
            durations[phase, default: 0] += max(0, time - phaseStartedAt)
            phase = next
            phaseStartedAt = time
        }
        events.append(String(format: "+%.2fs · %@", max(0, time - createdAt), message))
        events = Array(events.suffix(16))
    }

    mutating func finish(_ reason: String, at time: TimeInterval) {
        guard finishedAt == nil else { return }
        record(reason, phase: .finished, at: time)
        outcome = reason
        finishedAt = time
    }

    func duration(_ phase: Phase, at time: TimeInterval) -> TimeInterval {
        durations[phase, default: 0] + (self.phase == phase && finishedAt == nil ? max(0, time - phaseStartedAt) : 0)
    }

    var terminalTransportDescription: String? {
        guard let code = transportError else { return nil }
        let detail: String
        switch code {
        case -999:
            if outcome?.contains("음성 인식 내용 변경") == true {
                detail = "음성 인식 수정으로 앱이 이전 요청 취소"
            } else if outcome?.contains("기한") == true {
                detail = "판단 기한 만료로 앱이 요청 취소"
            } else if outcome?.contains("로컬 즉시 반응") == true {
                detail = "로컬 반응 우선으로 이전 판단 폐기"
            } else {
                detail = "요청 취소 · 종료 이유 함께 확인"
            }
        case -1001: detail = "URLSession 통신 시간 초과"
        case -1009: detail = "인터넷 연결 없음"
        case -1005: detail = "네트워크 연결 끊김"
        default: detail = "URLSession 통신 오류"
        }
        return "종료 통신 코드: \(code) · \(detail)"
    }

    func summary(at time: TimeInterval) -> String {
        let total = max(0, (finishedAt ?? time) - createdAt)
        return String(format: "전체 %.2fs · 대기열 %.2fs · 호출 간격 %.2fs · 통신 %.2fs · 발화 확정 %.2fs",
                      total, duration(.queued, at: time), duration(.throttle, at: time),
                      duration(.transport, at: time), duration(.speech, at: time))
    }
}

@MainActor
final class EmotionIntelligenceController: ObservableObject {
    /// Only finalized, current and grounded story judgments may award inventory.
    var onAcceptedStory: (@MainActor (UInt64, Emotion, String) -> Void)?
    enum ConversationState: String {
        case quiet, listening, receiving, awaitingReaction
    }
    @Published private(set) var conversationState: ConversationState = .quiet
    @Published private(set) var interactionEvents: [String] = []
    @Published private(set) var latestFeedbackTiming: ListeningFeedbackTiming?
    @Published private(set) var latestOutputDescription = "아직 감정 출력이 없어요."
    private var captureTimings: [UInt64: SpeechCaptureTiming] = [:]
    private var userIsSpeaking = false
    private var activitySpeechID: UInt64?
    private var presentationRequest: (id: UInt64, emotion: Emotion)?
    @Published private(set) var status = "감정 해석 준비 중"
    @Published private(set) var heardUtterance = ""
    @Published private(set) var latestListeningSegment = ""
    @Published private(set) var listeningTimingStatus = "의미 구간 인식 대기"
    @Published private(set) var interpretedEmotion: Emotion?
    @Published private(set) var isAwaitingReaction = false {
        didSet {
            if userIsSpeaking {
                conversationState = .listening
            } else if isAwaitingReaction {
                conversationState = .awaitingReaction
            } else {
                conversationState = .quiet
            }
        }
    }
    @Published private(set) var diagnosticTraces: [EmotionDiagnosticTrace] = []
    var diagnosticBudget: String { "판단 한도 \(Int(gate.lifetime))초 · 최소 호출 간격 \(usesListeningReactions ? minimumListeningInterval : EmotionTiming.minimumRequestInterval)초" }
    private var diagnosticSequence: UInt64 = 0
    private let hasInjectedInference: Bool
    private let usesLocalFeelingRules: @MainActor () -> Bool
    private let inferenceEnabled: @MainActor () -> Bool
    private let requiresExactSpeechMatch: Bool
    private let rechecksFinalSpeech: @MainActor () -> Bool
    private let usesHandContext: Bool
    private let allowsSpeechPreviews: Bool
    private let usesListeningReactions: Bool
    private let minimumListeningInterval: TimeInterval
    private struct Reaction {
        let emotion: Emotion
        let listening: ListeningDecision?
        init(emotion: Emotion) { self.emotion = emotion; listening = nil }
        init(listening: ListeningDecision) {
            self.listening = listening
            emotion = listening.directEmotion ?? .idle
        }
    }
    private struct Situation: Encodable {
        let requestID: UInt64
        let utterance: String
        let latestSegment: String?
        let hand: String
        let speechFinal: Bool
        let previousTurns: [EmotionConversation.Turn]
        let currentPetEmotion: String
        let storyContext: StoryConversation.Snapshot?
    }
    private struct Request {
        let diagnosticID: UInt64
        let prompt: String
        let ticket: EmotionDecisionGate.Ticket
        let speechID: UInt64?
        let speechText: String?
        let speechFinal: Bool
        let createdAt: TimeInterval
        let recognizedAt: TimeInterval
        let captureTiming: SpeechCaptureTiming?
        var inferenceStartedAt: TimeInterval? = nil
    }
    private struct Speech {
        let text: String
        let time: TimeInterval
        let id: UInt64
        let isFinal: Bool
    }
    private let infer: @MainActor (String) async throws -> Reaction
    private let unavailableReason: @MainActor () -> String?
    private var gate: EmotionDecisionGate
    private var worker: Task<Void, Never>?
    private var inference: Task<Reaction, Error>?
    private var timeout: Task<Void, Never>?
    private var deferredReaction: Task<Void, Never>?
    private var pending: Request?
    private var lifecycle: UInt64 = 0
    private var onEmotion: (@MainActor (Emotion) -> Void)?
    private var onAcknowledgement: (@MainActor (Emotion) -> Void)?
    private var recentSpeech: Speech?
    private var conversation = EmotionConversation()
    private var storyConversation = StoryConversation()
    private var listeningFlow = ListeningSpeechFlow()
    private var incrementalTask: Task<Void, Never>?
    private var immediateFeeling: (id: UInt64, text: String, emotion: Emotion)?
    private var queuedStoryCandidate: Speech?
    private var lastStorySubmission: (id: UInt64, text: String, at: TimeInterval, isFinal: Bool)?
    private var pendingStorySummary: (id: UInt64, text: String, summary: String, emotion: Emotion?, evidence: String)?
    private var onListeningReaction: (@MainActor (ListeningDecision) -> Void)?
    private var speechSequence: UInt64 = 0
    private var displayedEmotion: Emotion = .idle
    private var runningRequest: Request?
    private var heldDecision: (request: Request, reaction: Reaction)?
    private var speechReaction: (id: UInt64, emotion: Emotion)?
    private var immediateSpeechID: UInt64?
    private var recentGesture: (description: String, time: TimeInterval)?
    private var observedHand: (description: String, time: TimeInterval)?
    private var lastGestureSubmission: TimeInterval = -.infinity

    init(
        infer: (@MainActor (String) async throws -> Emotion)? = nil,
        unavailableReason: @escaping @MainActor () -> String? = { nil },
        decisionLifetime: TimeInterval = EmotionTiming.decisionLifetime,
        allowsSpeechPreviews: Bool = false,
        rechecksFinalSpeech: @escaping @MainActor () -> Bool = { false },
        usesHandContext: Bool = true,
        usesListeningReactions: Bool = false,
        minimumListeningInterval: TimeInterval = EmotionTiming.listeningRequestInterval,
        inferListening: (@MainActor (String) async throws -> ListeningDecision)? = nil,
        usesLocalFeelingRules: @escaping @MainActor () -> Bool = { true },
        inferenceEnabled: @escaping @MainActor () -> Bool = { true },
        requiresExactSpeechMatch: Bool = false
    ) {
        self.usesLocalFeelingRules = usesLocalFeelingRules
        self.inferenceEnabled = inferenceEnabled
        self.requiresExactSpeechMatch = requiresExactSpeechMatch
        self.rechecksFinalSpeech = rechecksFinalSpeech
        self.usesHandContext = usesHandContext
        self.allowsSpeechPreviews = allowsSpeechPreviews
        self.usesListeningReactions = usesListeningReactions || inferListening != nil
        self.minimumListeningInterval = max(0, minimumListeningInterval)
        gate = EmotionDecisionGate(lifetime: decisionLifetime)
        hasInjectedInference = inferListening != nil || infer != nil
        if let inferListening {
            self.infer = { Reaction(listening: try await inferListening($0)) }
        } else if let infer {
            self.infer = { Reaction(emotion: try await infer($0)) }
        } else {
            // Production uses local speech rules only. Injectable decisions are
            // retained for deterministic coordinator regression checks.
            self.infer = { _ in Reaction(emotion: .idle) }
        }
        self.unavailableReason = unavailableReason
    }

    func start(onEmotion: @escaping @MainActor (Emotion) -> Void, currentEmotion: Emotion = .idle,
               onAcknowledgement: @escaping @MainActor (Emotion) -> Void = { _ in },
               onListeningReaction: @escaping @MainActor (ListeningDecision) -> Void = { _ in }) {
        stop()
        displayedEmotion = currentEmotion
        self.onEmotion = onEmotion
        self.onAcknowledgement = onAcknowledgement
        self.onListeningReaction = onListeningReaction
        if usesListeningReactions { startIncrementalListening() }
        let unavailable = unavailableReason()
        if let unavailable {
            status = unavailable
        } else if hasInjectedInference && inferenceEnabled() {
            status = "문맥 판단 대기"
        } else {
            status = "로컬 반응 대기"
        }
    }

    func receiveSpeech(_ text: String, at time: TimeInterval, isFinal: Bool = true, utteranceID: UInt64? = nil,
                       captureTiming: SpeechCaptureTiming? = nil) {
        guard onEmotion != nil, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let utteranceID, let captureTiming {
            captureTimings[utteranceID] = captureTiming
            for key in captureTimings.keys.sorted().dropLast(8) { captureTimings.removeValue(forKey: key) }
        }
        if usesListeningReactions {
            speechSequence &+= 1
            receiveStorySpeech(text, at: time, isFinal: isFinal, id: utteranceID ?? speechSequence)
            return
        }
        let id: UInt64
        if let utteranceID { id = utteranceID }
        else { speechSequence &+= 1; id = speechSequence }
        let text = String(text.suffix(300))
        // Repeated final callbacks must not issue another request after completion.
        if isFinal, let previous = recentSpeech,
           previous.id == id, previous.text == text, previous.isFinal { return }
        let speech = Speech(text: text, time: time, id: id, isFinal: isFinal)
        recentSpeech = speech
        heardUtterance = text
        if isFinal {
            recordInteraction("발화 #\(id) · 인식 확정")
        }
        if isFinal {
            conversation.record(id: id, text: text, at: time)
            if let reaction = speechReaction, reaction.id == id {
                conversation.noteReaction(reaction.emotion, for: id)
            }
        }
        // Preview and final recognition callbacks describe the same utterance.
        // Consume it once, without replaying Happy or submitting another judgment.
        if immediateSpeechID == id {
            isAwaitingReaction = false
            return
        }
        if let emotion = SpeechPhrasePolicy.immediateEmotion(text) {
            immediateSpeechID = id
            protectImmediateEmotion(emotion, at: time)
            speechReaction = (id, emotion)
            conversation.noteReaction(emotion, for: id)
            interpretedEmotion = emotion
            onEmotion?(emotion)
            return
        }
        // Production waits for the existing stable/final utterance boundary.
        // Partial text still powers local keyword reactions and listening cues.
        if !isFinal && !allowsSpeechPreviews {
            isAwaitingReaction = true
            status = "발화 확정 대기 · 미리보기는 전송하지 않음"
            return
        }
        if isFinal {
            if let heldDecision, matches(heldDecision.request, speech: speech),
               gate.isCurrent(heldDecision.request.ticket, at: time) {
                self.heldDecision = nil
                timeout?.cancel()
                timeout = nil
                recordTrace(heldDecision.request, "발화 확정 · 수신된 AI 판단 재사용")
                applyReaction(heldDecision.reaction, request: heldDecision.request, at: time)
                return
            }
            // A final confirmation reuses the in-flight preview; no second model call.
            if let request = runningRequest, matches(request, speech: speech), gate.isCurrent(request.ticket, at: time) {
                recordTrace(request, "발화 확정 · 진행 중인 미리보기 요청 재사용")
                return
            }
            if let request = pending, matches(request, speech: speech), gate.isCurrent(request.ticket, at: time) {
                recordTrace(request, "발화 확정 · 대기열의 미리보기 요청 재사용")
                return
            }
        }
        submit(at: time, source: isFinal ? "발화 확정" : "발화 미리보기")
    }

    @discardableResult
    func observeListeningTranscript(_ text: String, utteranceID: UInt64, at time: TimeInterval) -> Bool {
        guard usesListeningReactions, onEmotion != nil else { return false }
        let changedMeaning = listeningFlow.observe(text, id: utteranceID, at: time)
        if changedMeaning {
            invalidateSpeech(reason: listeningFlow.invalidatesPresentedReaction
                ? "판단 근거 수정 · 이전 판단/표시 취소"
                : "이야기 전환 · 이전 추론 취소 / 표시 반응 유지")
            storyConversation.invalidateSummary()
            // Retain the submitted prefix across a continuation, both to avoid
            // sending it again and to identify only the newly added clause.
            if listeningFlow.invalidatesPresentedReaction { lastStorySubmission = nil }
        }
        var final = false
        if let recentSpeech {
            final = recentSpeech.id == utteranceID && recentSpeech.text == text && recentSpeech.isFinal
        }
        recentSpeech = Speech(text: String(text.suffix(800)), time: time, id: utteranceID, isFinal: final)
        heardUtterance = String(text.suffix(800))
        // A continuation cancels obsolete inference, not the visible empathy.
        // Corrections/recognition rewrites still remove an unsupported expression.
        return changedMeaning && listeningFlow.invalidatesPresentedReaction
    }

    private func receiveStorySpeech(_ text: String, at time: TimeInterval, isFinal: Bool, id: UInt64) {
        let text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(800))
        if isFinal, let previous = recentSpeech,
           previous.id == id, previous.text == text, previous.isFinal { return }
        observeListeningTranscript(text, utteranceID: id, at: time)
        recentSpeech = Speech(text: text, time: time, id: id, isFinal: isFinal)
        if isFinal {
            storyConversation.record(id: id, text: text, at: time)
            conversation.record(id: id, text: text, at: time)
            if usesLocalFeelingRules(), let feeling = ImmediateFeelingRule.feeling(in: text) {
                onAcceptedStory?(id, feeling.emotion, feeling.evidence)
            }
            if !rechecksFinalSpeech(), let pendingStorySummary, pendingStorySummary.id == id, pendingStorySummary.text == text {
                storyConversation.updateSummary(pendingStorySummary.summary, at: time)
                if let emotion = pendingStorySummary.emotion {
                    onAcceptedStory?(id, emotion, pendingStorySummary.evidence)
                }
            }
            pendingStorySummary = nil
        }
        if immediateSpeechID == id { return }
        if let emotion = SpeechPhrasePolicy.immediateEmotion(text) {
            immediateSpeechID = id
            protectImmediateEmotion(emotion, at: time)
            onEmotion?(emotion)
            return
        }
        if isFinal, let heldDecision, heldDecision.reaction.listening?.scope == .petInteraction,
           heldDecision.request.speechID == id, heldDecision.request.speechText == text,
           gate.isCurrent(heldDecision.request.ticket, at: time) {
            if !userIsSpeaking {
                self.heldDecision = nil
                timeout?.cancel()
                timeout = nil
                applyReaction(heldDecision.reaction, request: heldDecision.request, at: time)
            }
            return
        }
        submitStoryCandidate(at: time)
    }

    private func startIncrementalListening() {
        incrementalTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                guard let self, self.onEmotion != nil else { return }
                self.submitStoryCandidate(at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    private func submitStoryCandidate(at time: TimeInterval) {
        // A current clause waiting behind another request uses the same bounded
        // window as inference; queueing must not silently erase it after 3s.
        guard let latest = recentSpeech, time - latest.time <= gate.lifetime,
              immediateSpeechID != latest.id else { return }
        // Production story reactions wait for finalized text and actual speech to stop.
        guard !requiresExactSpeechMatch || allowsSpeechPreviews || latest.isFinal else { return }
        guard !requiresExactSpeechMatch || allowsSpeechPreviews || !userIsSpeaking else { return }
        let text: String
        if latest.isFinal {
            guard SpeechPhrasePolicy.canCommit(latest.text) || SpeechPhrasePolicy.canInterpretDuringSpeech(latest.text),
                  listeningFlow.containsCurrentMeaning(latest.text) else { return }
            text = latest.text
        } else {
            guard let candidate = listeningFlow.stableCandidate(at: time) else { return }
            text = candidate
        }
        if usesLocalFeelingRules(),
           immediateFeeling?.id != latest.id || immediateFeeling?.text != text,
           let feeling = ImmediateFeelingRule.feeling(in: text) {
            let emotion = feeling.emotion
            immediateFeeling = (latest.id, text, emotion)
            let intent: ListeningIntent
            switch emotion {
            case .happy, .expectation:
                intent = .celebrate
            case .surprised:
                intent = .surprise
            default:
                intent = .concern
            }
            var decision = ListeningDecision(scope: .story, intent: intent, intensity: 1,
                confidence: 0.95, petEmotion: emotion.modelName, summary: "",
                evidence: feeling.evidence)
            // A short direct animation (e.g. the entry greeting) may temporarily
            // occupy the eyes. Keep this grounded reaction eligible for handoff.
            decision.validUntil = time + EmotionTiming.decisionLifetime
            decision.utteranceID = latest.id
            decision.timing = ListeningFeedbackTiming(requestID: 0, recognizedAt: latest.time,
                startedAt: time, receivedAt: time,
                speechStartedAt: captureTimings[latest.id]?.startedAt,
                speechEndedAt: captureTimings[latest.id]?.endedAt,
                confirmedAt: latest.isFinal ? latest.time : nil)
            latestFeedbackTiming = decision.timing
            latestOutputDescription = "로컬 · \(emotion.modelName)"
            if latest.isFinal {
                onAcceptedStory?(latest.id, emotion, feeling.evidence)
            }
            onListeningReaction?(decision)
            listeningTimingStatus = "로컬 즉시 반응 · \(emotion.modelName)"
        }
        guard hasInjectedInference, inferenceEnabled() else { return }
        // Let one request finish instead of repeatedly canceling it during speech.
        // Only the most recent stable candidate waits behind it.
        if let runningRequest, gate.isCurrent(runningRequest.ticket, at: time) {
            let oldText = runningRequest.speechText ?? ""
            let newClause = text != oldText && SpeechPhrasePolicy.canCommit(text)
            if runningRequest.speechID != latest.id || newClause || (rechecksFinalSpeech() && latest.isFinal && !runningRequest.speechFinal) {
                queuedStoryCandidate = Speech(text: text, time: latest.time, id: latest.id, isFinal: latest.isFinal)
                listeningTimingStatus = "최신 의미 구간 대기 · 진행 중인 판단 후 처리"
            }
            return
        }
        if let pending, gate.isCurrent(pending.ticket, at: time) { return }
        if let last = lastStorySubmission {
            guard time - last.at >= minimumListeningInterval else { return }
            if last.id == latest.id {
                guard text != last.text || (rechecksFinalSpeech() && latest.isFinal && !last.isFinal) else { return }
                if !latest.isFinal, text.hasPrefix(last.text), text.count - last.text.count < 2 { return }
            }
        }
        // Keep the complete recognized prefix for grounding/corrections, but
        // identify newly added words separately from earlier emotional events.
        var previous: String?
        if let lastStorySubmission {
            if lastStorySubmission.id == latest.id {
                previous = lastStorySubmission.text
            }
        }
        // A protected hand/name animation may delay submission. Do not mark the
        // speech as submitted until the gate can actually issue a request.
        guard gate.canBegin(at: time) else { return }
        let latestSegment = listeningFlow.latestSegment(in: text, after: previous)
        listeningFlow.anchorSubmitted(text)
        lastStorySubmission = (latest.id, text, time, latest.isFinal)
        submit(at: time, source: latest.isFinal ? "발화 확정" : "안정된 의미 구간",
               speechOverride: Speech(text: text, time: latest.time, id: latest.id, isFinal: latest.isFinal),
               latestSegment: latestSegment)
    }

    /// Called by the view when the closed-lid pose has actually been published.
    func updateDisplayedEmotion(_ emotion: Emotion) {
        displayedEmotion = emotion
        if let request = presentationRequest, request.emotion == emotion {
            recordInteraction("요청 #\(request.id) · 실제 표정 표시: \(emotion.modelName)")
            presentationRequest = nil
        }
    }

    func receiveVoiceActivity(_ active: Bool, utteranceID: UInt64) {
        guard onEmotion != nil, userIsSpeaking != active else { return }
        userIsSpeaking = active
        if active {
            activitySpeechID = utteranceID
            if !usesListeningReactions { invalidateSpeech(reason: "새 발화 감지 · 이전 판단 취소") }
            conversationState = .listening
            status = "듣는 중"
            recordInteraction("발화 #\(utteranceID) · 음성 감지 / 듣기 시작")
        } else {
            conversationState = .receiving
            recordInteraction("발화 #\(activitySpeechID ?? utteranceID) · 말끝 감지 / 무음 수신 반응")
            if let heldDecision, heldDecision.reaction.listening != nil,
               let speech = recentSpeech, speech.isFinal, matches(heldDecision.request, speech: speech),
               gate.isCurrent(heldDecision.request.ticket, at: ProcessInfo.processInfo.systemUptime) {
                self.heldDecision = nil
                timeout?.cancel()
                timeout = nil
                applyReaction(heldDecision.reaction, request: heldDecision.request,
                              at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    private func recordInteraction(_ event: String) {
#if DEBUG
        print("[EmotionFlow] \(event) uptime=\(ProcessInfo.processInfo.systemUptime)")
#endif
        interactionEvents.append(String(format: "%.3fs · %@", ProcessInfo.processInfo.systemUptime, event))
        interactionEvents = Array(interactionEvents.suffix(48))
    }

    func invalidateSpeech(reason: String = "음성 인식 내용 변경 · 이전 판단 취소") {
        LatencyAudit.record("invalidated_\(reason)")
        pendingStorySummary = nil
        immediateFeeling = nil
        queuedStoryCandidate = nil
        listeningTimingStatus = "발화 수정 · 이전 판단 취소"
        finishOpenTraces(reason)
        isAwaitingReaction = false
        presentationRequest = nil
        interpretedEmotion = nil
        conversationState = userIsSpeaking ? .listening : .quiet
        gate.invalidate()
        pending = nil
        inference?.cancel()
        timeout?.cancel()
        recentSpeech = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
    }

    func receiveGesture(_ description: String, at time: TimeInterval, interpret: Bool = true) {
        guard onEmotion != nil else { return }
        recentGesture = (description, time)
        guard usesHandContext else { return }
        guard interpret, time - lastGestureSubmission >= EmotionTiming.minimumRequestInterval else { return }
        // Do not let a camera event submit the unfinished transcript indirectly.
        // Keep the gesture as context for the coming final speech request instead.
        if userIsSpeaking || (!allowsSpeechPreviews && recentSpeech.map { !$0.isFinal && time - $0.time <= 4 } == true) {
            status = "발화 확정 대기 · 손동작을 발화 맥락에 통합"
            return
        }
        lastGestureSubmission = time
        submit(at: time, source: "손동작")
    }

    func observeHand(_ description: String, at time: TimeInterval) {
        observedHand = (description, time)
    }

    func protectImmediateEmotion(_ emotion: Emotion, at time: TimeInterval, duration: TimeInterval = 2) {
        protectImmediateExpression(.emotion(emotion), at: time, duration: duration)
    }

    func protectImmediateExpression(
        _ request: CharacterExpressionRequest,
        at time: TimeInterval,
        duration: TimeInterval = 2
    ) {
        let emotion = request.eyeEmotion
        inference?.cancel()
        isAwaitingReaction = false
        finishOpenTraces("로컬 즉시 반응 우선: \(emotion.modelName)")
        gate.protect(emotion, at: time, duration: duration)
        pending = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        status = "즉시 반응 · \(request)"
    }

    func resetHand() {
        recentGesture = nil
        observedHand = nil
        guard usesHandContext else { return }
        finishOpenTraces("손 추적 초기화 · 이전 판단 취소")
        isAwaitingReaction = false
        recentGesture = nil
        observedHand = nil
        pending = nil
        gate.invalidate()
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
    }

    func stop() {
        incrementalTask?.cancel()
        incrementalTask = nil
        listeningFlow = ListeningSpeechFlow()
        lastStorySubmission = nil
        pendingStorySummary = nil
        finishOpenTraces("화면 비활성화 / 세션 종료")
        isAwaitingReaction = false
        conversationState = .quiet
        userIsSpeaking = false
        activitySpeechID = nil
        captureTimings.removeAll()
        latestFeedbackTiming = nil
        latestOutputDescription = "아직 감정 출력이 없어요."
        presentationRequest = nil
        lifecycle &+= 1
        worker?.cancel()
        inference?.cancel()
        timeout?.cancel()
        worker = nil
        inference = nil
        timeout = nil
        pending = nil
        onEmotion = nil
        onAcknowledgement = nil
        onListeningReaction = nil
        recentSpeech = nil
        conversation.reset()
        storyConversation = StoryConversation()
        speechSequence = 0
        displayedEmotion = .idle
        runningRequest = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        speechReaction = nil
        immediateSpeechID = nil
        heardUtterance = ""
        latestListeningSegment = ""
        immediateFeeling = nil
        queuedStoryCandidate = nil
        listeningTimingStatus = "의미 구간 인식 대기"
        interpretedEmotion = nil
        recentGesture = nil
        observedHand = nil
        lastGestureSubmission = -.infinity
        gate = EmotionDecisionGate(lifetime: gate.lifetime)
    }

    // 최근 손동작 → 최근 손 관측 → 정보 없음 순서로 선택합니다.
    private func handDescription(at time: TimeInterval) -> String {
        if !usesHandContext {
            return "speech-only classification; ignore hand gestures"
        }
        if let recentGesture, time - recentGesture.time <= 4 {
            return recentGesture.description
        }
        if let observedHand, time - observedHand.time <= 0.5 {
            return observedHand.description
        }
        return "no recent hand gesture"
    }

    private func submit(at time: TimeInterval, source: String, speechOverride: Speech? = nil, latestSegment: String? = nil) {
        guard hasInjectedInference, inferenceEnabled() else { return }
        if let reason = unavailableReason() {
            isAwaitingReaction = false
            status = reason
            return
        }
        guard let ticket = gate.begin(at: time) else { return }
        interpretedEmotion = nil
        latestListeningSegment = latestSegment ?? ""
        if usesListeningReactions { listeningTimingStatus = "의미 구간 인식 · 판단 요청 대기" }
        let speech: Speech?
        if let speechOverride {
            speech = speechOverride
        } else if let recentSpeech, time - recentSpeech.time <= 4 {
            speech = recentSpeech
        } else {
            speech = nil
        }
        isAwaitingReaction = speech != nil

        let storyContext: StoryConversation.Snapshot?
        if usesListeningReactions {
            storyContext = storyConversation.snapshot(excluding: speech?.id, at: time)
        } else {
            storyContext = nil
        }
        let situation = Situation(
            requestID: diagnosticSequence &+ 1,
            utterance: speech?.text ?? "",
            latestSegment: latestSegment,
            hand: handDescription(at: time),
            speechFinal: speech?.isFinal ?? true,
            previousTurns: conversation.previousTurns(excluding: speech?.id, at: time),
            currentPetEmotion: displayedEmotion.modelName,
            storyContext: storyContext
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(situation), let prompt = String(data: data, encoding: .utf8) else { return }
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        finishOpenTraces("새 상황으로 대체 · 이전 판단 폐기")
        // An obsolete in-flight request still needs its own cancellation deadline
        // so the serial worker can move on to the latest queued request.
        if runningRequest == nil {
            timeout?.cancel()
            timeout = nil
        }
        diagnosticSequence &+= 1
        diagnosticTraces.insert(EmotionDiagnosticTrace(
            id: diagnosticSequence,
            input: source, at: time, decisionLifetime: ticket.deadline - time
        ), at: 0)
        diagnosticTraces = Array(diagnosticTraces.prefix(12))
        recordInteraction("발화 #\(speech?.id ?? activitySpeechID ?? 0) · 요청 #\(diagnosticSequence) 접수")
        pending = Request(diagnosticID: diagnosticSequence, prompt: prompt, ticket: ticket,
                          speechID: speech?.id, speechText: speech?.text,
                          speechFinal: speech?.isFinal ?? true, createdAt: time, recognizedAt: speech?.time ?? time,
                          captureTiming: speech.flatMap { captureTimings[$0.id] })
        if worker == nil { startWorker() }
    }

    private func startWorker() {
        let token = lifecycle
        worker = Task { [weak self] in
            guard let self else { return }
            while let queuedRequest = self.pending, !Task.isCancelled, self.lifecycle == token {
                var startedRequest = queuedRequest
                startedRequest.inferenceStartedAt = ProcessInfo.processInfo.systemUptime
                let request = startedRequest
                self.pending = nil
                guard self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) else {
                    if self.pending == nil { self.isAwaitingReaction = false }
                    self.finishTrace(request, "전송 전 판단 기한 만료 / 상황 변경")
                    self.status = "요청 대기 중 판단 기한 만료 · 기존 규칙 사용"
                    continue
                }
                LatencyAudit.record("inference_start", utterance: request.speechID, request: request.diagnosticID)
                self.status = "감정 판단 중"
                if self.usesListeningReactions {
                    self.listeningTimingStatus = String(format: "#%llu · 인식 → 판단 시작 %.0fms",
                        request.diagnosticID, max(0, (request.inferenceStartedAt ?? request.createdAt) - request.recognizedAt) * 1000)
                }
                self.recordInteraction("요청 #\(request.diagnosticID) · 추론 시작")
                self.recordTrace(request, "추론 시작", phase: .preparing)
                self.runningRequest = request
                self.recordTrace(request, "판단 응답 대기", phase: .transport)
                let infer = self.infer
                let inference = Task { try await infer(request.prompt) }
                self.inference = inference
                self.timeout = Task { [weak self] in
                    let delay = max(0, request.ticket.deadline - ProcessInfo.processInfo.systemUptime)
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    inference.cancel()
                    guard let self, self.lifecycle == token, self.pending == nil,
                          self.gate.isCurrent(request.ticket, at: request.ticket.deadline) else { return }
                    self.expire(request)
                }
                do {
                    let rawReaction = try await inference.value
                    LatencyAudit.record("inference_response", utterance: request.speechID, request: request.diagnosticID)
                    let reaction: Reaction
                    if var decision = rawReaction.listening {
                        decision.timing = ListeningFeedbackTiming(requestID: request.diagnosticID,
                            recognizedAt: request.recognizedAt,
                            startedAt: request.inferenceStartedAt ?? request.createdAt,
                            receivedAt: ProcessInfo.processInfo.systemUptime,
                            speechStartedAt: request.captureTiming?.startedAt,
                            speechEndedAt: request.captureTiming?.endedAt,
                            confirmedAt: request.speechFinal ? request.recognizedAt : nil)
                        reaction = Reaction(listening: decision)
                    } else { reaction = rawReaction }
                    if let decision = reaction.listening {
                        LatencyAudit.record("decision_\(decision.scope.rawValue)_\(decision.meaning.rawValue)_\(decision.petEmotion)",
                            utterance: request.speechID, request: request.diagnosticID)
                    }
                    let emotion = reaction.emotion
                    guard self.lifecycle == token, !Task.isCancelled else {
                        self.recordTrace(request, "응답 표시 생략 · lifecycleCurrent=\(self.lifecycle == token) workerCancelled=\(Task.isCancelled)")
                        return
                    }
                    let now = ProcessInfo.processInfo.systemUptime
                    if let timing = reaction.listening?.timing,
                       let index = self.diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) {
                        self.diagnosticTraces[index].feedbackTiming = timing
                    }
                    if let newer = self.queuedStoryCandidate, newer.id != request.speechID {
                        self.isAwaitingReaction = false
                        LatencyAudit.record("response_superseded", utterance: request.speechID, request: request.diagnosticID)
                        self.finishTrace(request, "새 의미 구간 대기 · 이전 구간 응답 표시 생략")
                    } else if self.gate.isCurrent(request.ticket, at: now) {
                        self.recordInteraction("요청 #\(request.diagnosticID) · 판단 결과 수신: \(emotion.modelName)")
                        self.interpretedEmotion = emotion
                        if let timing = reaction.listening?.timing {
                            self.listeningTimingStatus = timing.summary(displayedAt: nil)
                            self.latestFeedbackTiming = timing
                            if let decision = reaction.listening {
                                let output = decision.storyEmotion ?? decision.directEmotion
                                self.latestOutputDescription = output.map { "#\(request.diagnosticID) · \($0.modelName)" }
                                    ?? "#\(request.diagnosticID) · \(decision.nonExpressiveStatus)"
                            }
                        }
                        self.recordTrace(request, "감정 해석 완료: \(emotion.modelName)", phase: .preparing)
                        if reaction.listening?.scope == .petInteraction,
                           self.userIsSpeaking || self.recentSpeech?.isFinal != true {
                            self.heldDecision = (request, reaction)
                            self.recordTrace(request, "일상 판단 수신 · 말끝 확인 대기", phase: .speech)
                        } else if reaction.listening == nil, let speech = self.recentSpeech, self.matches(request, speech: speech),
                           !speech.isFinal, !SpeechPhrasePolicy.canReactEarly(speech.text) {
                            self.heldDecision = (request, reaction)
                            self.recordTrace(request, "응답은 수신 완료 · 발화 확정 대기", phase: .speech)
                            self.status = "AI: \(emotion) · 문장 완성 확인 중"
                        } else {
                            self.applyReaction(reaction, request: request, at: now)
                        }
                    } else if self.pending == nil {
                        self.isAwaitingReaction = false
                        if self.gate.isCurrent(request.ticket, at: request.ticket.deadline) {
                            self.expire(request)
                        } else {
                            self.finishTrace(request, "응답 폐기 · 더 최신 상황으로 변경")
                        }
                    }
                } catch {
                    LatencyAudit.record("failure_\(self.failureStatus(error))", utterance: request.speechID, request: request.diagnosticID)
                    guard self.lifecycle == token, !Task.isCancelled else { return }
                    if self.pending == nil { self.isAwaitingReaction = false }
                    if self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) {
                        let message = self.failureStatus(error)
                        self.status = message
                        self.finishTrace(request, message)
                    } else if self.gate.isCurrent(request.ticket, at: request.ticket.deadline) {
                        self.expire(request)
                    } else {
                        self.finishTrace(request, "요청 취소 · 상황 변경")
                    }
                }
                if self.heldDecision == nil {
                    self.timeout?.cancel()
                    self.timeout = nil
                }
                self.inference = nil
                self.runningRequest = nil
                if self.queuedStoryCandidate != nil {
                    self.queuedStoryCandidate = nil
                    self.submitStoryCandidate(at: ProcessInfo.processInfo.systemUptime)
                }
            }
            guard self.lifecycle == token else { return }
            self.worker = nil
        }
    }

    private func recordTrace(_ request: Request, _ message: String,
                             phase: EmotionDiagnosticTrace.Phase? = nil) {
#if DEBUG
        print("[EmotionFlow][#\(request.diagnosticID)] \(message) uptime=\(ProcessInfo.processInfo.systemUptime)")
#endif
        guard let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) else { return }
        diagnosticTraces[index].record(message, phase: phase, at: ProcessInfo.processInfo.systemUptime)
    }

    private func finishTrace(_ request: Request, _ reason: String) {
#if DEBUG
        print("[EmotionFlow][#\(request.diagnosticID)] 종료 · \(reason) uptime=\(ProcessInfo.processInfo.systemUptime)")
#endif
        guard let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) else { return }
        if diagnosticTraces[index].finishedAt == nil {
            LatencyAudit.record("trace_end_\(reason)", utterance: request.speechID, request: request.diagnosticID)
        }
        diagnosticTraces[index].finish(reason, at: ProcessInfo.processInfo.systemUptime)
    }

    private func finishOpenTraces(_ reason: String) {
        let now = ProcessInfo.processInfo.systemUptime
        for index in diagnosticTraces.indices where diagnosticTraces[index].finishedAt == nil {
            diagnosticTraces[index].finish(reason, at: now)
        }
    }

    private func expire(_ request: Request) {
        // Both the deadline task and transport cancellation can arrive together.
        guard let trace = diagnosticTraces.first(where: { $0.id == request.diagnosticID }), trace.finishedAt == nil else { return }
        let reason: String
        let budget = Int((request.ticket.deadline - trace.createdAt).rounded())
        switch trace.phase {
        case .speech:
            reason = "발화 확정 대기 만료 · AI 응답은 수신 완료"
        case .throttle:
            reason = "호출 간격 대기 중 판단 기한 \(budget)초 만료"
        case .queued:
            reason = "직전 요청 종료 대기 중 판단 기한 \(budget)초 만료"
        default:
            if requiresExactSpeechMatch {
                reason = "모델 판단 기한 \(budget)초 만료"
            } else {
                reason = "통신 대기 중 판단 기한 \(budget)초 만료 · 네트워크/서버 구분 불가"
            }
        }
        isAwaitingReaction = false
        heldDecision = nil
        status = reason + " · 기존 규칙 사용"
        finishTrace(request, reason)
    }

    private func failureStatus(_ error: Error) -> String {
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return "통신 시간 초과 (-1001) · 기존 규칙 사용"
            case .notConnectedToInternet: return "인터넷 연결 없음 (-1009) · 기존 규칙 사용"
            case .networkConnectionLost: return "통신 연결 끊김 (-1005) · 기존 규칙 사용"
            case .cancelled: return "통신 요청 취소 (-999) · 기존 규칙 사용"
            default: return "통신 오류 (\(error.code.rawValue)) · 기존 규칙 사용"
            }
        }
        if let reason = (error as? LocalizedError)?.errorDescription {
            return reason
        }
        return "감정 판단 실패 · 기존 규칙 사용"
    }

    var diagnosticReport: String {
        let now = ProcessInfo.processInfo.systemUptime
        return (["상호작용 타임라인 (시스템 가동 후 초):\n" + interactionEvents.joined(separator: "\n"), diagnosticBudget, "현재 상태: \(status)"] +
                diagnosticTraces.map { trace in
                    "#\(trace.id) · \(trace.date.formatted()) · \(trace.input)\n\(trace.outcome ?? trace.phase.rawValue)\n\(trace.summary(at: now))\n" + (trace.events + trace.networkDetails + (trace.terminalTransportDescription.map { [$0] } ?? [])).joined(separator: "\n")
                }).joined(separator: "\n\n")
    }

    private func matches(_ request: Request, speech: Speech) -> Bool {
        // Final judgments require an exact match; previews may retain an unchanged stable prefix.
        if requiresExactSpeechMatch {
            if allowsSpeechPreviews, !request.speechFinal, let text = request.speechText {
                return request.speechID == speech.id && speech.text.hasPrefix(text)
                    && listeningFlow.preserves(text, id: speech.id)
            }
            return request.speechID == speech.id && request.speechText == speech.text
        }
        if usesListeningReactions, let id = request.speechID, let text = request.speechText {
            return listeningFlow.preserves(text, id: id)
        }
        return request.speechID == speech.id && request.speechText == speech.text
    }

    private func applyReaction(_ reaction: Reaction, request: Request, at time: TimeInterval) {
        guard let decision = reaction.listening else {
            apply(reaction.emotion, request: request, at: time)
            return
        }
        recordTrace(request, "경청 전달 검사 · valid=\(decision.isValid) current=\(gate.isCurrent(request.ticket, at: time)) speechExists=\(recentSpeech != nil) speechMatches=\(recentSpeech.map { matches(request, speech: $0) } ?? false)")
        guard decision.isValid, gate.isCurrent(request.ticket, at: time),
              let speech = recentSpeech, matches(request, speech: speech) else {
            isAwaitingReaction = false
            finishTrace(request, "일상 반응 폐기 · 발화 진행 / 맥락 변경 / 불완전 문장")
            return
        }
        if requiresExactSpeechMatch, !allowsSpeechPreviews, decision.scope == .story, userIsSpeaking {
            heldDecision = (request, reaction)
            recordTrace(request, "일상 감정 보류 · 사용자 발화 종료 대기", phase: .speech)
            return
        }
        if requiresExactSpeechMatch, decision.storyEmotion == nil && decision.directEmotion == nil {
            isAwaitingReaction = false
            status = decision.nonExpressiveStatus
            finishTrace(request, decision.nonExpressiveStatus)
            var currentDecision = decision
            currentDecision.utteranceID = speech.id
            currentDecision.validUntil = request.ticket.deadline
            onListeningReaction?(currentDecision)
            return
        }
        if decision.directEmotion != nil {
            guard !userIsSpeaking, speech.isFinal,
                  request.speechID == speech.id, request.speechText == speech.text else {
                isAwaitingReaction = false
                finishTrace(request, "양파카 직접 상호작용 · 발화 확정 전 보류")
                return
            }
            // Direct pet interactions use finalized speech, independently of hands.
            apply(reaction.emotion, request: request, at: time)
        } else {
            isAwaitingReaction = false
            // Confidence alone cannot authorize an early expression: require a
            // clear meaning, verbatim grounded evidence, and a recent opportunity.
            let evidence = decision.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
            let grounded = !evidence.isEmpty && request.speechText?.contains(evidence) == true
            recordTrace(request, "표시 조건 · valid=\(decision.isValid) current=\(gate.isCurrent(request.ticket, at: time)) speaking=\(userIsSpeaking) final=\(speech.isFinal) meaning=\(decision.meaning.rawValue) grounded=\(grounded) confidence=\(decision.confidence) intensity=\(decision.intensity)")
            guard decision.meaning == .clear, grounded else {
                finishTrace(request, "무언 반응 보류 · 의미 / 근거 / 반응 시점 불충분")
                return
            }
            if decision.scope == .story {
                guard speech.id == request.speechID, let original = request.speechText,
                      StoryResponseRelevance.allows(original: original, latest: speech.text,
                          emotion: decision.storyEmotion ?? .idle) else {
                    LatencyAudit.record("response_superseded", utterance: request.speechID, request: request.diagnosticID)
                    finishTrace(request, "새 감정/정정/발화 전환 · 이전 반응 보류")
                    return
                }
            }
            if decision.confidence >= 0.7, decision.scope == .story {
                if request.speechFinal || (!rechecksFinalSpeech() && speech.isFinal && speech.id == request.speechID && speech.text == request.speechText) {
                    storyConversation.updateSummary(decision.summary, at: time)
                    if let emotion = decision.storyEmotion {
                        onAcceptedStory?(speech.id, emotion, evidence)
                    }
                } else if !speech.isFinal, let id = request.speechID, let text = request.speechText {
                    // A provisional recap becomes memory only after this exact
                    // phrase is finalized, without a duplicate inference request.
                    pendingStorySummary = (id, text, decision.summary, decision.storyEmotion, evidence)
                }
            }
            status = "일상 표정 · \(decision.storyEmotion?.modelName ?? "idle")"
            finishTrace(request, "무언 경청 판단: \(decision.intent.rawValue)")
            var currentDecision = decision
            currentDecision.utteranceID = speech.id
            // The revision gate and relevance checks above decide whether a
            // slower result still describes the current story. Keep its original
            // bounded request deadline instead of silently dropping it at 3s.
            currentDecision.validUntil = request.ticket.deadline
            if let immediateFeeling, immediateFeeling.id == request.speechID,
               immediateFeeling.text == request.speechText,
               immediateFeeling.emotion == decision.storyEmotion {
                status = "로컬 표정 판단 일치 · \(immediateFeeling.emotion.modelName)"
                return
            }
            recordTrace(request, "경청 표시 콜백 전달 · emotion=\(currentDecision.storyEmotion?.modelName ?? "없음") callback=\(onListeningReaction != nil)")
            onListeningReaction?(currentDecision)
        }
    }

    private func apply(_ emotion: Emotion, request: Request, at time: TimeInterval) {
        // A final confirmation must not acknowledge the same early reaction twice.
        if let id = request.speechID, speechReaction?.id == id, speechReaction?.emotion == emotion {
            finishTrace(request, "같은 발화의 반응 중복 방지")
            isAwaitingReaction = false
            return
        }
        if emotion != .idle, emotion == displayedEmotion, request.speechID != nil {
            isAwaitingReaction = false
            if gate.acceptAcknowledgement(emotion, ticket: request.ticket, at: time) {
                if let id = request.speechID {
                    conversation.noteReaction(emotion, for: id)
                    speechReaction = (id, emotion)
                }
                finishTrace(request, "현재 표정에 작은 재반응: \(emotion.modelName)")
                status = "AI: \(emotion) · 작은 재반응"
                onAcknowledgement?(emotion)
            } else {
                finishTrace(request, "작은 재반응 간격 제한 · 표정 유지")
            }
            return
        }
        if emotion == .idle {
            isAwaitingReaction = false
            finishTrace(request, "idle 판단 · 현재 표정 유지")
            status = "AI: idle · 현재 표정 유지"
        } else if gate.accept(emotion, ticket: request.ticket, at: time) {
            isAwaitingReaction = false
            finishTrace(request, "표정 전환 요청: \(emotion.modelName)")
            status = "AI: \(emotion) · 표정 전환 요청"
            if let id = request.speechID {
                conversation.noteReaction(emotion, for: id)
                speechReaction = (id, emotion)
            }
            presentationRequest = (request.diagnosticID, emotion)
            onEmotion?(emotion)
        } else if let delay = gate.delayForDistinctReaction(emotion, ticket: request.ticket, at: time) {
            deferredReaction?.cancel()
            recordTrace(request, String(format: "표정 전환 간격 대기 %.2fs", delay), phase: .expression)
            status = "AI: \(emotion) · 표정 전환 대기"
            let token = lifecycle
            deferredReaction = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                guard let self, self.lifecycle == token else { return }
                guard self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) else {
                    self.finishTrace(request, "표정 전환 대기 후 판단 기한 만료 / 상황 변경")
                    return
                }
                self.apply(emotion, request: request, at: ProcessInfo.processInfo.systemUptime)
            }
        } else {
            isAwaitingReaction = false
            finishTrace(request, "중복 / 즉시 반응 보호 · 현재 표정 유지")
            status = "AI: \(emotion) · 중복 또는 즉시 반응 보호로 유지"
        }
    }

}
