import Combine
import Foundation

@MainActor
final class OSOEmotionIntelligenceController: ObservableObject {
    @Published private(set) var status = "감정 해석 준비 중"
    @Published private(set) var heardUtterance = ""
    @Published private(set) var interpretedEmotion: OSOEmotion?
    private struct Situation: Encodable {
        let utterance: String
        let hand: String
        let speechFinal: Bool
        let previousTurns: [OSOEmotionConversation.Turn]
        let currentPetEmotion: String
    }
    private struct Request {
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
    private var gate = OSOEmotionDecisionGate()
    private var worker: Task<Void, Never>?
    private var inference: Task<OSOEmotion, Error>?
    private var timeout: Task<Void, Never>?
    private var deferredReaction: Task<Void, Never>?
    private var pending: Request?
    private var lifecycle: UInt64 = 0
    private var onEmotion: (@MainActor (OSOEmotion) -> Void)?
    private var recentSpeech: Speech?
    private var conversation = OSOEmotionConversation()
    private var speechSequence: UInt64 = 0
    private var displayedEmotion: OSOEmotion = .idle
    private var runningRequest: Request?
    private var heldDecision: (request: Request, emotion: OSOEmotion)?
    private var speechReaction: (id: UInt64, emotion: OSOEmotion)?
    private var recentGesture: (description: String, time: TimeInterval)?
    private var observedHand: (description: String, time: TimeInterval)?
    private var lastGestureSubmission: TimeInterval = -.infinity

    init(
        infer: (@MainActor (String) async throws -> OSOEmotion)? = nil,
        unavailableReason: @escaping @MainActor () -> String? = OSOGeminiEmotionReasoner.unavailableReason
    ) {
        if let infer {
            self.infer = infer
        } else {
            let reasoner = OSOGeminiEmotionReasoner()
            self.infer = reasoner.infer
        }
        self.unavailableReason = unavailableReason
    }

    func start(onEmotion: @escaping @MainActor (OSOEmotion) -> Void, currentEmotion: OSOEmotion = .idle) {
        stop()
        displayedEmotion = currentEmotion
        self.onEmotion = onEmotion
        let unavailable = unavailableReason()
        status = unavailable ?? "Gemini · 상황 대기"
    }

    func receiveSpeech(_ text: String, at time: TimeInterval, isFinal: Bool = true, utteranceID: UInt64? = nil) {
        guard onEmotion != nil, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let id: UInt64
        if let utteranceID { id = utteranceID }
        else { speechSequence &+= 1; id = speechSequence }
        let text = String(text.suffix(300))
        let speech = Speech(text: text, time: time, id: id, isFinal: isFinal)
        recentSpeech = speech
        heardUtterance = text
        if isFinal {
            conversation.record(id: id, text: text, at: time)
            if let reaction = speechReaction, reaction.id == id {
                conversation.noteReaction(reaction.emotion, for: id)
            }
            if let heldDecision, matches(heldDecision.request, speech: speech),
               gate.isCurrent(heldDecision.request.ticket, at: time) {
                self.heldDecision = nil
                apply(heldDecision.emotion, request: heldDecision.request, at: time)
                return
            }
            // A final confirmation reuses the in-flight preview; no second model call.
            if let request = runningRequest, matches(request, speech: speech), gate.isCurrent(request.ticket, at: time) { return }
            if let request = pending, matches(request, speech: speech), gate.isCurrent(request.ticket, at: time) { return }
        }
        submit(at: time)
    }

    func updateDisplayedEmotion(_ emotion: OSOEmotion) { displayedEmotion = emotion }

    func invalidateSpeech() {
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
        guard interpret, time - lastGestureSubmission >= 1.5 else { return }
        lastGestureSubmission = time
        submit(at: time)
    }

    func observeHand(_ description: String, at time: TimeInterval) {
        observedHand = (description, time)
    }

    func protectImmediateEmotion(_ emotion: OSOEmotion, at time: TimeInterval) {
        gate.protect(emotion, at: time)
        pending = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        status = "즉시 반응 · \(emotion)"
    }

    func resetHand() {
        recentGesture = nil
        observedHand = nil
        pending = nil
        gate.invalidate()
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
    }

    func stop() {
        lifecycle &+= 1
        worker?.cancel()
        inference?.cancel()
        timeout?.cancel()
        worker = nil
        inference = nil
        timeout = nil
        pending = nil
        onEmotion = nil
        recentSpeech = nil
        conversation.reset()
        speechSequence = 0
        displayedEmotion = .idle
        runningRequest = nil
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        speechReaction = nil
        heardUtterance = ""
        interpretedEmotion = nil
        recentGesture = nil
        observedHand = nil
        lastGestureSubmission = -.infinity
        gate = OSOEmotionDecisionGate()
    }

    private func submit(at time: TimeInterval) {
        if let reason = unavailableReason() { status = reason; return }
        guard let ticket = gate.begin(at: time) else { return }
        interpretedEmotion = nil
        let speech = recentSpeech.flatMap { time - $0.time <= 4 ? $0 : nil }
        let situation = Situation(
            utterance: speech?.text ?? "",
            hand: recentGesture.flatMap { time - $0.time <= 4 ? $0.description : nil }
                ?? observedHand.flatMap { time - $0.time <= 0.5 ? $0.description : nil }
                ?? "no recent hand gesture",
            speechFinal: speech?.isFinal ?? true,
            previousTurns: conversation.previousTurns(excluding: speech?.id, at: time),
            currentPetEmotion: String(describing: displayedEmotion)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(situation), let prompt = String(data: data, encoding: .utf8) else { return }
        deferredReaction?.cancel()
        deferredReaction = nil
        heldDecision = nil
        pending = Request(prompt: prompt, ticket: ticket, speechID: speech?.id, speechText: speech?.text)
        if worker == nil { startWorker() }
    }

    private func startWorker() {
        let token = lifecycle
        worker = Task { [weak self] in
            guard let self else { return }
            while let request = self.pending, !Task.isCancelled, self.lifecycle == token {
                self.pending = nil
                guard self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) else {
                    self.status = "상황 변경 또는 응답 지연 · 기존 규칙 사용"
                    continue
                }
                self.status = "Gemini · 감정 해석 중"
                self.runningRequest = request
                let infer = self.infer
                let inference = Task { try await infer(request.prompt) }
                self.inference = inference
                self.timeout = Task { [weak self] in
                    let delay = max(0, request.ticket.deadline - ProcessInfo.processInfo.systemUptime)
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    inference.cancel()
                    guard let self, self.lifecycle == token, self.pending == nil else { return }
                    self.status = "AI 응답 지연 · 기존 규칙 사용"
                }
                do {
                    let emotion = try await inference.value
                    guard self.lifecycle == token, !Task.isCancelled else { return }
                    let now = ProcessInfo.processInfo.systemUptime
                    if self.gate.isCurrent(request.ticket, at: now) {
                        self.interpretedEmotion = emotion
                        if let speech = self.recentSpeech, self.matches(request, speech: speech),
                           !speech.isFinal, !OSOSpeechPhrasePolicy.canReactEarly(speech.text) {
                            self.heldDecision = (request, emotion)
                            self.status = "AI: \(emotion) · 문장 완성 확인 중"
                        } else {
                            self.apply(emotion, request: request, at: now)
                        }
                    }
                } catch {
                    guard self.lifecycle == token, !Task.isCancelled else { return }
                    if self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) {
                        self.status = (error as? OSOGeminiEmotionReasoner.Failure)?.status
                            ?? "Gemini 연결 또는 해석 실패 · 기존 규칙 사용"
                    }
                }
                self.timeout?.cancel()
                self.timeout = nil
                self.inference = nil
                self.runningRequest = nil
            }
            guard self.lifecycle == token else { return }
            self.worker = nil
        }
    }

    private func matches(_ request: Request, speech: Speech) -> Bool {
        request.speechID == speech.id && request.speechText == speech.text
    }

    private func apply(_ emotion: OSOEmotion, request: Request, at time: TimeInterval) {
        if emotion == .idle {
            status = "AI: idle · 현재 표정 유지"
        } else if gate.accept(emotion, ticket: request.ticket, at: time) {
            status = "AI: \(emotion) · 표정 전환 요청"
            if let id = request.speechID {
                conversation.noteReaction(emotion, for: id)
                speechReaction = (id, emotion)
            }
            onEmotion?(emotion)
        } else if let delay = gate.delayForDistinctReaction(emotion, ticket: request.ticket, at: time) {
            deferredReaction?.cancel()
            status = "AI: \(emotion) · 표정 전환 대기"
            let token = lifecycle
            deferredReaction = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                guard let self, self.lifecycle == token,
                      self.gate.isCurrent(request.ticket, at: ProcessInfo.processInfo.systemUptime) else { return }
                self.apply(emotion, request: request, at: ProcessInfo.processInfo.systemUptime)
            }
        } else {
            status = "AI: \(emotion) · 중복 또는 즉시 반응 보호로 유지"
        }
    }

}
