import Combine
import Foundation

/// In-memory request metadata only. No recognized speech, credentials or body text.
nonisolated struct OSOEmotionDiagnosticTrace: Identifiable {
    enum Phase: String {
        case queued = "요청 처리 대기열"
        case preparing = "요청 준비 / 응답 해석"
        case throttle = "최소 호출 간격 대기"
        case transport = "통신 대기 (네트워크 + 서버)"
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

    init(id: UInt64, input: String, at time: TimeInterval, decisionLifetime: TimeInterval = OSOEmotionTiming.decisionLifetime) {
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
final class OSOEmotionIntelligenceController: ObservableObject {
    enum ConversationState: String {
        case quiet, listening, receiving, awaitingReaction
    }
    @Published private(set) var conversationState: ConversationState = .quiet
    @Published private(set) var interactionEvents: [String] = []
    private var userIsSpeaking = false
    private var activitySpeechID: UInt64?
    private var presentationRequest: (id: UInt64, emotion: OSOEmotion)?
    @Published private(set) var status = "감정 해석 준비 중"
    @Published private(set) var heardUtterance = ""
    @Published private(set) var interpretedEmotion: OSOEmotion?
    @Published private(set) var isAwaitingReaction = false {
        didSet {
            conversationState = userIsSpeaking ? .listening : (isAwaitingReaction ? .awaitingReaction : .quiet)
        }
    }
    @Published private(set) var diagnosticTraces: [OSOEmotionDiagnosticTrace] = []
    var diagnosticBudget: String { "판단 한도 \(Int(gate.lifetime))초 · 최소 호출 간격 \(OSOEmotionTiming.minimumRequestInterval)초" }
    var diagnosticModel: String { realReasoner?.diagnosticModel ?? "테스트 추론기" }
    private var diagnosticSequence: UInt64 = 0
    private let realReasoner: OSOGeminiEmotionReasoner?
    private let usesHandContext: Bool
    private let allowsSpeechPreviews: Bool
    private struct Situation: Encodable {
        let utterance: String
        let hand: String
        let speechFinal: Bool
        let previousTurns: [OSOEmotionConversation.Turn]
        let currentPetEmotion: String
    }
    private struct Request {
        let diagnosticID: UInt64
        let prompt: String
        let ticket: OSOEmotionDecisionGate.Ticket
        let speechID: UInt64?
        let speechText: String?
    }
    private struct Speech {
        let text: String
        let time: TimeInterval
        let id: UInt64
        let isFinal: Bool
    }
    private let infer: @MainActor (String) async throws -> OSOEmotion
    private let unavailableReason: @MainActor () -> String?
    private var gate: OSOEmotionDecisionGate
    private var worker: Task<Void, Never>?
    private var inference: Task<OSOEmotion, Error>?
    private var timeout: Task<Void, Never>?
    private var deferredReaction: Task<Void, Never>?
    private var pending: Request?
    private var lifecycle: UInt64 = 0
    private var onEmotion: (@MainActor (OSOEmotion) -> Void)?
    private var onAcknowledgement: (@MainActor (OSOEmotion) -> Void)?
    private var recentSpeech: Speech?
    private var conversation = OSOEmotionConversation()
    private var speechSequence: UInt64 = 0
    private var displayedEmotion: OSOEmotion = .idle
    private var runningRequest: Request?
    private var heldDecision: (request: Request, emotion: OSOEmotion)?
    private var speechReaction: (id: UInt64, emotion: OSOEmotion)?
    private var immediateSpeechID: UInt64?
    private var recentGesture: (description: String, time: TimeInterval)?
    private var observedHand: (description: String, time: TimeInterval)?
    private var lastGestureSubmission: TimeInterval = -.infinity

    init(
        infer: (@MainActor (String) async throws -> OSOEmotion)? = nil,
        unavailableReason: @escaping @MainActor () -> String? = OSOGeminiEmotionReasoner.unavailableReason,
        decisionLifetime: TimeInterval = OSOEmotionTiming.decisionLifetime,
        allowsSpeechPreviews: Bool = false,
        usesHandContext: Bool = true
    ) {
        self.usesHandContext = usesHandContext
        self.allowsSpeechPreviews = allowsSpeechPreviews
        gate = OSOEmotionDecisionGate(lifetime: decisionLifetime)
        if let infer {
            self.infer = infer
            realReasoner = nil
        } else {
            let reasoner = OSOGeminiEmotionReasoner()
            self.infer = reasoner.infer
            realReasoner = reasoner
        }
        self.unavailableReason = unavailableReason
    }

    func start(onEmotion: @escaping @MainActor (OSOEmotion) -> Void, currentEmotion: OSOEmotion = .idle,
               onAcknowledgement: @escaping @MainActor (OSOEmotion) -> Void = { _ in }) {
        stop()
        displayedEmotion = currentEmotion
        self.onEmotion = onEmotion
        self.onAcknowledgement = onAcknowledgement
        let unavailable = unavailableReason()
        status = unavailable ?? "Gemini · 상황 대기"
    }

    func receiveSpeech(_ text: String, at time: TimeInterval, isFinal: Bool = true, utteranceID: UInt64? = nil) {
        guard onEmotion != nil, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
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
        // Consume it once, without replaying Happy or submitting it to Gemini.
        if immediateSpeechID == id {
            isAwaitingReaction = false
            return
        }
        if let emotion = OSOSpeechPhrasePolicy.immediateEmotion(text) {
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
                apply(heldDecision.emotion, request: heldDecision.request, at: time)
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

    /// Called by the view when the closed-lid pose has actually been published.
    func updateDisplayedEmotion(_ emotion: OSOEmotion) {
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
            invalidateSpeech(reason: "새 발화 감지 · 이전 판단 취소")
            conversationState = .listening
            status = "듣는 중 · 이전 반응 취소"
            recordInteraction("발화 #\(utteranceID) · 음성 감지 / 듣기 시작")
        } else {
            conversationState = .receiving
            recordInteraction("발화 #\(activitySpeechID ?? utteranceID) · 말끝 감지 / 무음 수신 반응")
        }
    }

    private func recordInteraction(_ event: String) {
        interactionEvents.append(String(format: "%.3fs · %@", ProcessInfo.processInfo.systemUptime, event))
        interactionEvents = Array(interactionEvents.suffix(48))
    }

    func invalidateSpeech(reason: String = "음성 인식 내용 변경 · 이전 판단 취소") {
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
        guard interpret, time - lastGestureSubmission >= OSOEmotionTiming.minimumRequestInterval else { return }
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

    func protectImmediateEmotion(_ emotion: OSOEmotion, at time: TimeInterval, duration: TimeInterval = 2) {
        isAwaitingReaction = false
        finishOpenTraces("로컬 즉시 반응 우선: \(emotion.modelName)")
        gate.protect(emotion, at: time, duration: duration)
        pending = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        status = "즉시 반응 · \(emotion)"
    }

    func resetHand() {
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
        finishOpenTraces("화면 비활성화 / 세션 종료")
        isAwaitingReaction = false
        conversationState = .quiet
        userIsSpeaking = false
        activitySpeechID = nil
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
        recentSpeech = nil
        conversation.reset()
        speechSequence = 0
        displayedEmotion = .idle
        runningRequest = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        speechReaction = nil
        immediateSpeechID = nil
        heardUtterance = ""
        interpretedEmotion = nil
        recentGesture = nil
        observedHand = nil
        lastGestureSubmission = -.infinity
        gate = OSOEmotionDecisionGate(lifetime: gate.lifetime)
    }

    private func submit(at time: TimeInterval, source: String) {
        if let reason = unavailableReason() {
            isAwaitingReaction = false
            status = reason
            return
        }
        guard let ticket = gate.begin(at: time) else { return }
        interpretedEmotion = nil
        let speech = recentSpeech.flatMap { time - $0.time <= 4 ? $0 : nil }
        isAwaitingReaction = speech != nil
        let situation = Situation(
            utterance: speech?.text ?? "",
            hand: usesHandContext ? (recentGesture.flatMap { time - $0.time <= 4 ? $0.description : nil }
                ?? observedHand.flatMap { time - $0.time <= 0.5 ? $0.description : nil }
                ?? "no recent hand gesture") : "speech-only classification; ignore hand gestures",
            speechFinal: speech?.isFinal ?? true,
            previousTurns: conversation.previousTurns(excluding: speech?.id, at: time),
            currentPetEmotion: displayedEmotion.modelName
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
        diagnosticTraces.insert(OSOEmotionDiagnosticTrace(
            id: diagnosticSequence,
            input: source, at: time, decisionLifetime: ticket.deadline - time
        ), at: 0)
        diagnosticTraces = Array(diagnosticTraces.prefix(12))
        recordInteraction("발화 #\(speech?.id ?? activitySpeechID ?? 0) · 요청 #\(diagnosticSequence) 접수")
        pending = Request(diagnosticID: diagnosticSequence, prompt: prompt, ticket: ticket, speechID: speech?.id, speechText: speech?.text)
        if worker == nil { startWorker() }
    }

    private func startWorker() {
        let token = lifecycle
        worker = Task { [weak self] in
            guard let self else { return }
            while let request = self.pending, !Task.isCancelled, self.lifecycle == token {
                self.pending = nil
                guard self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) else {
                    if self.pending == nil { self.isAwaitingReaction = false }
                    self.finishTrace(request, "전송 전 판단 기한 만료 / 상황 변경")
                    self.status = "요청 대기 중 판단 기한 만료 · 기존 규칙 사용"
                    continue
                }
                self.status = "Gemini · 감정 해석 중"
                self.recordInteraction("요청 #\(request.diagnosticID) · 추론 시작")
                self.recordTrace(request, "추론 시작", phase: .preparing)
                self.runningRequest = request
                self.realReasoner?.onDiagnosticEvent = { [weak self] event in
                    guard let self, self.lifecycle == token else { return }
                    self.recordTransport(event, request: request)
                }
                // Scripted inference has no transport callbacks; count its wait explicitly.
                if self.realReasoner == nil {
                    self.recordTrace(request, "테스트 추론 응답 대기", phase: .transport)
                }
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
                    let emotion = try await inference.value
                    guard self.lifecycle == token, !Task.isCancelled else { return }
                    let now = ProcessInfo.processInfo.systemUptime
                    if self.gate.isCurrent(request.ticket, at: now) {
                        self.recordInteraction("요청 #\(request.diagnosticID) · API 결과 수신: \(emotion.modelName)")
                        self.interpretedEmotion = emotion
                        self.recordTrace(request, "감정 해석 완료: \(emotion.modelName)", phase: .preparing)
                        if let speech = self.recentSpeech, self.matches(request, speech: speech),
                           !speech.isFinal, !OSOSpeechPhrasePolicy.canReactEarly(speech.text) {
                            self.heldDecision = (request, emotion)
                            self.recordTrace(request, "응답은 수신 완료 · 발화 확정 대기", phase: .speech)
                            self.status = "AI: \(emotion) · 문장 완성 확인 중"
                        } else {
                            self.apply(emotion, request: request, at: now)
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
            }
            guard self.lifecycle == token else { return }
            self.worker = nil
        }
    }

    private func recordTrace(_ request: Request, _ message: String,
                             phase: OSOEmotionDiagnosticTrace.Phase? = nil) {
        guard let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) else { return }
        diagnosticTraces[index].record(message, phase: phase, at: ProcessInfo.processInfo.systemUptime)
    }

    private func finishTrace(_ request: Request, _ reason: String) {
        guard let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) else { return }
        diagnosticTraces[index].finish(reason, at: ProcessInfo.processInfo.systemUptime)
    }

    private func finishOpenTraces(_ reason: String) {
        let now = ProcessInfo.processInfo.systemUptime
        for index in diagnosticTraces.indices where diagnosticTraces[index].finishedAt == nil {
            diagnosticTraces[index].finish(reason, at: now)
        }
    }

    private func recordTransport(_ event: OSOGeminiEmotionReasoner.DiagnosticEvent, request: Request) {
        switch event {
        case .throttle(let delay):
            recordTrace(request, String(format: "최소 호출 간격 대기 예정 %.2fs", delay), phase: .throttle)
        case .sending(let bytes):
            recordTrace(request, "HTTP 전송 시작 · 요청 \(bytes) bytes", phase: .transport)
        case .response(let http, let bytes):
            if let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }),
               diagnosticTraces[index].finishedAt == nil { diagnosticTraces[index].http = http }
            recordTrace(request, "HTTP \(http) 수신 · 응답 \(bytes) bytes", phase: .preparing)
        case .networkError(let code):
            if let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) {
                diagnosticTraces[index].transportError = code
            }
            recordTrace(request, "통신 오류 · URLError \(code)")
        case .quotaCooldown(let delay):
            recordTrace(request, String(format: "429 이후 재호출 차단 · 남은 %.1fs", delay), phase: .preparing)
        case .metrics(let metrics):
            // Enrich even a finished trace: URLSession publishes metrics after
            // cancellation. Never replace its outcome, phase or elapsed totals.
            if let index = diagnosticTraces.firstIndex(where: { $0.id == request.diagnosticID }) {
                diagnosticTraces[index].networkDetails = metrics.lines
            }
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
            reason = "통신 대기 중 판단 기한 \(budget)초 만료 · 네트워크/서버 구분 불가"
        }
        isAwaitingReaction = false
        heldDecision = nil
        status = reason + " · 기존 규칙 사용"
        finishTrace(request, reason)
    }

    private func failureStatus(_ error: Error) -> String {
        if let error = error as? OSOGeminiEmotionReasoner.Failure { return error.status }
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return "통신 시간 초과 (-1001) · 기존 규칙 사용"
            case .notConnectedToInternet: return "인터넷 연결 없음 (-1009) · 기존 규칙 사용"
            case .networkConnectionLost: return "통신 연결 끊김 (-1005) · 기존 규칙 사용"
            case .cancelled: return "통신 요청 취소 (-999) · 기존 규칙 사용"
            default: return "통신 오류 (\(error.code.rawValue)) · 기존 규칙 사용"
            }
        }
        return "Gemini 연결 또는 해석 실패 · 기존 규칙 사용"
    }

    var diagnosticReport: String {
        let now = ProcessInfo.processInfo.systemUptime
        return (["상호작용 타임라인 (시스템 가동 후 초):\n" + interactionEvents.joined(separator: "\n"), "모델: \(diagnosticModel)", diagnosticBudget, "현재 상태: \(status)"] +
                diagnosticTraces.map { trace in
                    "#\(trace.id) · \(trace.date.formatted()) · \(trace.input)\n\(trace.outcome ?? trace.phase.rawValue)\n\(trace.summary(at: now))\n" + (trace.events + trace.networkDetails + (trace.terminalTransportDescription.map { [$0] } ?? [])).joined(separator: "\n")
                }).joined(separator: "\n\n")
    }

    private func matches(_ request: Request, speech: Speech) -> Bool {
        request.speechID == speech.id && request.speechText == speech.text
    }

    private func apply(_ emotion: OSOEmotion, request: Request, at time: TimeInterval) {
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
