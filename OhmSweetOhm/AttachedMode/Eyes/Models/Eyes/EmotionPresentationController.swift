// EmotionPresentationController.swift
// 현재 감정, 눈 깜빡임, 윙크와 경청 표정의 재생 순서를 관리합니다.
// 직접 반응과 경청 표정을 구분하며 눈을 감은 순간에 표정을 바꿔 전환이 튀지 않도록 합니다.
// @Published 값은 눈 화면이 읽는 애니메이션 상태입니다. Task 취소와 회차 검사는 화면 종료 뒤의 오래된 애니메이션을 막습니다.
// 하드웨어에서 시작된 반응은 BLE로 다시 보내지 않습니다. 시간·보간 수식·실행 순서는 표정 모양과 타이밍에 영향을 줍니다.

import Combine
import CoreGraphics
import SwiftUI

private enum EmotionEventSource {
    case explicitRequest
    case automaticCompletion
}

@MainActor
final class EmotionPresentationController: ObservableObject {
    private let lifecycleDiagnosticID = String(UUID().uuidString.prefix(8))

    private func traceLifecycle(_ event: String, file: StaticString = #fileID, line: UInt = #line) {
        LatencyAudit.record("eye_lifecycle_\(event)_controller_\(lifecycleDiagnosticID)_active_\(isActive)_caller_\(file):\(line)")
    }
    @Published private(set) var displayedEmotion: Emotion = .idle
    @Published private(set) var usesEatingSound = false
    private var suppressesHardwareOutput = false
    var onEmotionVoiceRequested: (@MainActor (Emotion) -> Void)?
    @Published private(set) var soundCueID: UInt64 = 0
    @Published private(set) var soundCueEmotion: Emotion = .idle
    @Published private(set) var listeningVoiceCueID: UInt64 = 0
    @Published private(set) var transitionProgress: CGFloat = 0
    @Published private(set) var blinkProgress: CGFloat = 0
    @Published private(set) var blinkPresentationPhase: BlinkPresentationPhase = .generalClosing
    @Published private(set) var tensionOffsetX: CGFloat = 0
    @Published private(set) var sourcePose = EyePose(emotion: .idle)
    @Published private(set) var attentionWeight: CGFloat = 0
    @Published private(set) var socialBlinkProgress: CGFloat = 0
    @Published private(set) var winkProgress: CGFloat = 0
    private var winkTask: Task<Void, Never>?
    private var pendingWinkCount = 0
    @Published private(set) var isAcknowledging = false
    @Published private(set) var gazeLockWeight: CGFloat = 0
    @Published private(set) var isReacting = false
    @Published private(set) var speechIsActive = false
    @Published private(set) var speechIrisScale: CGFloat = 1
    @Published private(set) var listeningGazeWeight: CGFloat = 0
    @Published private(set) var listeningSoundCueID: UInt64 = 0
    private var listeningSoundPolicy = ListeningSoundPolicy()
    private var listeningUtteranceConfirmed = false
    private var listeningGazeReleaseTask: Task<Void, Never>?
    @Published private(set) var awaitingReaction = false
    @Published private(set) var listeningNodOffset: CGFloat = 0
    @Published private(set) var listeningIntent: ListeningIntent?
    @Published private(set) var listeningEmotion: Emotion?
    @Published private(set) var listeningSourcePose: EyePose?
    @Published private(set) var listeningTransitionProgress: CGFloat = 1
    @Published private(set) var listeningReactionWeight: CGFloat = 0
    @Published private(set) var listeningReactionStatus = "경청 반응 대기" {
        didSet { debugPresentation(listeningReactionStatus) }
    }

    private func debugPresentation(_ message: String) {
#if DEBUG
        print("[EmotionPresentation] \(message) uptime=\(ProcessInfo.processInfo.systemUptime)")
#endif
    }
    @Published private(set) var lastPresentedListeningRequestID: UInt64?
    @Published private(set) var listeningFeedbackTiming = "아직 표시한 경청 반응이 없어요."

    private var pendingExpression: CharacterExpressionRequest?
    private var storyReactionAfterNod: ListeningDecision?
    private var noddedStoryUtterances: [UInt64] = []
    private var speechNodTask: Task<Void, Never>?
    private var hasTimedSpeechNod = false
    private var presenceTask: Task<Void, Never>?
    private var listeningCues = ListeningCueScheduler()
    private var listeningReactionTask: Task<Void, Never>?
    var defersListeningReactionsDuringSpeech = false
    private var pendingListeningReaction: ListeningDecision?
    private var pendingListeningTask: Task<Void, Never>?
    private var lastListeningReactionAt: TimeInterval = -.infinity
    private var listeningTransitionStartedAt: TimeInterval = -.infinity
    private var lastEngagementAt = ProcessInfo.processInfo.systemUptime
    private var attentionReleaseTask: Task<Void, Never>?
    private var socialTask: Task<Void, Never>?
    private var socialGeneration: UInt64 = 0
    private var socialCueIsRunning = false
    private var ordinaryBlinkIsRunning = false
    private var blinkCloseReadyAt: TimeInterval = 0
    private var immediateAttentionTask: Task<Void, Never>?
    private var attentionProtectedUntil: TimeInterval = 0
    private var lastBlinkAt: TimeInterval = -.infinity
    private var lastAcknowledgementAt: TimeInterval = -.infinity
    private var isTransitioning = false

    private let blinkSpec: BlinkMotionSpec
    private let tensionSpec: TensionMotionSpec
    private let onExpressionRequested: @MainActor (CharacterExpressionRequest) -> Void
    private let clock = ContinuousClock()
    private let optionalBlinkSchedulingMargin: TimeInterval = 0.03
    private var presentationTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var isActive = false
    private var reducesMotion = false
    private var gazePhase: GazeMotion.Phase = .searching
    private var idleBlinkScheduler = IdleBlinkScheduler()
    private var isIdleBlinking = false
    private var restingEmotion: Emotion = .idle
    private var careProtectedUntil: TimeInterval = 0
    private var remoteProtectedUntil: TimeInterval = 0
    private var isPresentingRemote = false

    /// A guide may start only after the opening/reaction sequence has fully opened the eyes.
    var canPresentGuide: Bool {
        isActive && !isReacting && !isTransitioning && !ordinaryBlinkIsRunning
            && !socialCueIsRunning && winkTask == nil && blinkProgress == 0
    }

    func presentCareEmotion(_ emotion: Emotion, fromHardware: Bool = false) {
        // A newer direct care action may replace the previous one.
        careProtectedUntil = 0
        presentImmediateEmotion(emotion, fromHardware: fromHardware)
        careProtectedUntil = ProcessInfo.processInfo.systemUptime + EyeMotionSpec.spec(for: emotion).totalDuration
    }

    /// Care state changes the baseline without interrupting an in-flight reaction.
    func setRestingEmotion(_ emotion: Emotion) {
        guard restingEmotion != emotion else { return }
        let old = restingEmotion
        restingEmotion = emotion
        if isActive, isIdleBlinking, !isTransitioning, displayedEmotion == old {
            presentEmotion(.idle)
        }
    }

    init(
        onExpressionRequested: @escaping @MainActor (CharacterExpressionRequest) -> Void = { _ in }
    ) {
        blinkSpec = .standard
        tensionSpec = .angry
        self.onExpressionRequested = onExpressionRequested
    }

    convenience init(
        onEmotionRequested: @escaping @MainActor (Emotion) -> Void
    ) {
        self.init(onExpressionRequested: { request in
            if case let .emotion(emotion) = request { onEmotionRequested(emotion) }
        })
    }

    init(
        blinkSpec: BlinkMotionSpec,
        tensionSpec: TensionMotionSpec,
        onExpressionRequested: @escaping @MainActor (CharacterExpressionRequest) -> Void = { _ in }
    ) {
        self.blinkSpec = blinkSpec
        self.tensionSpec = tensionSpec
        self.onExpressionRequested = onExpressionRequested
    }

    convenience init(
        blinkSpec: BlinkMotionSpec,
        tensionSpec: TensionMotionSpec,
        onEmotionRequested: @escaping @MainActor (Emotion) -> Void
    ) {
        self.init(
            blinkSpec: blinkSpec,
            tensionSpec: tensionSpec,
            onExpressionRequested: { request in
                if case let .emotion(emotion) = request { onEmotionRequested(emotion) }
            }
        )
    }

    func start(reducesMotion: Bool = false, file: StaticString = #fileID, line: UInt = #line) {
        traceLifecycle("start_call", file: file, line: line)
        self.reducesMotion = reducesMotion
        guard !isActive else { return }
        isActive = true
        LatencyAudit.record("eye_screen_started")
        beginPresenceLoop()
        beginIdleBlinkLoop()
    }

    func setReducesMotion(_ reducesMotion: Bool) {
        self.reducesMotion = reducesMotion
        if reducesMotion {
            cancelSocialCue()
            speechIrisScale = 1
        }
    }

    /// Called once per attached-screen appearance, independently of scene resumes.
    func presentWakeUp(onAwake: (@MainActor () -> Void)? = nil) {
        guard isActive else { return }
        cancelPendingListeningReaction()
        cancelListeningReaction()
        cancelWink()
        cancelSocialCue()
        invalidateCurrentSequence()
        pendingExpression = nil
        isReacting = true
        isTransitioning = true
        usesEatingSound = false

        // Close synchronously so the first visible frame starts asleep.
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sourcePose = EyePose(emotion: .idle)
            publishDisplayedEmotion(.idle)
            transitionProgress = 1
            attentionWeight = 0
            tensionOffsetX = 0
            blinkPresentationPhase = .generalOpening
            blinkProgress = reducesMotion ? 0 : 1
        }

        let token = generation
        presentationTask = Task { [weak self] in
            guard let self else { return }
            do {
                if !self.reducesMotion {
                    try await self.sleep(0.35, token: token)
                    // A tentative half-open look, then one heavy, sleepy blink.
                    self.animateBlink(to: 0.55, duration: 0.75, curve: .easeInOut)
                    try await self.sleep(1.0, token: token)
                    self.blinkPresentationPhase = .generalClosing
                    self.animateBlink(to: 1, duration: 0.45, curve: .easeInOut)
                    try await self.sleep(0.60, token: token)
                    self.blinkPresentationPhase = .generalOpening
                    self.animateBlink(to: 0, duration: 1.0, curve: .easeInOut)
                    try await self.sleep(1.0, token: token)
                    self.recordCompletedBlink()
                    try await self.sleep(0.40, token: token)
                }
                try self.ensureCurrent(token)
                self.isTransitioning = false
                // Keep the existing entry greeting after the eyes have woken up.
                if let onAwake { onAwake() }
                else { self.presentEmotion(.greeting) }
            } catch {
                // Leaving the screen or a direct interaction owns the next pose.
            }
        }
    }

    /// Keep the keepsake eyes visible, then restore the ordinary eyes at full closure.
    func presentOnboardingMemory(messageCount: Int = 1,
                                 onNextMessage: @escaping @MainActor () -> Void = {},
                                 onClosed: @escaping @MainActor () -> Void) {
        guard isActive else { return }
        cancelPendingListeningReaction()
        cancelListeningReaction()
        cancelWink()
        cancelSocialCue()
        invalidateCurrentSequence()
        isReacting = true
        isTransitioning = true
        let token = generation
        presentationTask = Task { [weak self] in
            guard let self else { return }
            do {
                let count = max(1, messageCount)
                for index in 0..<count {
                    // Reading time stays intact when Reduce Motion shortens animations.
                    try await self.sleep(until: self.clock.now.advanced(by: .seconds(3)), token: token)
                    if index < count - 1 { onNextMessage() }
                }
                try await self.performBlinkSwap(spec: .emotionToIdle, token: token) {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        self.sourcePose = EyePose(emotion: .idle)
                        self.publishDisplayedEmotion(.idle)
                        self.transitionProgress = 1
                        onClosed()
                    }
                }
                self.isReacting = false
                self.isTransitioning = false
                self.beginIdleBlinkLoop(reusing: token)
            } catch { }
        }
    }

    func setSpeechIrisScale(_ scale: Double) {
        let value: CGFloat = isActive && !reducesMotion && scale.isFinite
            ? CGFloat(min(max(scale, 0.96), 1.08)) : 1
        if abs(speechIrisScale - value) >= 0.0003 || value == 1 {
            withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : 0.10)) {
                speechIrisScale = value
            }
        }
    }

    func setSpeechActive(_ active: Bool) {
        guard speechIsActive != active else { return }
        speechIsActive = active
        speechNodTask?.cancel()
        speechNodTask = nil
        if active {
            listeningUtteranceConfirmed = false
            hasTimedSpeechNod = false
            speechNodTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, self.isActive, self.speechIsActive,
                      !self.isReacting, !self.isTransitioning,
                      self.listeningReactionWeight == 0,
                      ProcessInfo.processInfo.systemUptime >= self.careProtectedUntil else { return }
                self.hasTimedSpeechNod = true
                // A listening cue must not cancel an in-flight emotion decision.
                self.requestListeningNod(at: ProcessInfo.processInfo.systemUptime)
                self.requestHardwareExpression(.action(.nod))
            }
        }
        lastEngagementAt = ProcessInfo.processInfo.systemUptime
        listeningCues.observeSpeech(active, at: lastEngagementAt)
        listeningSoundPolicy.observeSpeech(active, at: lastEngagementAt)
        updateListeningGaze()
        idleBlinkScheduler.observeSpeech(active, at: ProcessInfo.processInfo.systemUptime)
        updateAttention()
        if active {
            // A blink already closing must finish, rather than become a tiny
            // aborted blink followed by another source's full blink.
            if !socialCueIsRunning || isAcknowledging { cancelSocialCue() }
            interruptPendingExpression()
        }
    }

    func observeListeningTranscript(_ text: String, isFinal: Bool) {
        listeningUtteranceConfirmed = isFinal
        lastEngagementAt = ProcessInfo.processInfo.systemUptime
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            listeningSoundPolicy.observeTranscript(text, at: lastEngagementAt)
            updateListeningGaze()
        }
        listeningCues.observeTranscript(text, isFinal: isFinal, at: ProcessInfo.processInfo.systemUptime)
        if let pending = pendingListeningReaction, let emotion = pending.storyEmotion {
            let evidence = pending.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
            let relevant: Bool
            if !evidence.isEmpty, !text.contains(where: { "?？\"'“”‘’".contains($0) }),
               let range = text.range(of: evidence, options: .backwards) {
                relevant = StoryResponseRelevance.allows(original: evidence,
                    latest: String(text[range.lowerBound...]), emotion: emotion)
            } else {
                relevant = false
            }
            if !relevant {
                cancelPendingListeningReaction()
                listeningReactionStatus = "대기 반응 취소 · 발화 수정/새 의미 구간"
            }
        }
    }

    func invalidateListeningTranscript() {
        cancelStoryNod()
        lastPresentedListeningRequestID = nil
        listeningCues.invalidateTranscript()
        // A recognition correction invalidates emotion, not receipt of speech.
        cancelPendingListeningReaction()
        cancelListeningReaction()
        listeningReactionStatus = "표시 취소 · 발화 내용 수정/이야기 전환"
    }

    private func cancelStoryNod() {
        if storyReactionAfterNod != nil {
            storyReactionAfterNod = nil
            cancelPendingListeningReaction()
            invalidateCurrentSequence()
            sourcePose = EyePose(emotion: restingEmotion)
            publishDisplayedEmotion(restingEmotion)
            transitionProgress = 1
            resetTransientState()
            beginIdleBlinkLoop()
        }
    }

    func presentListeningReaction(_ decision: ListeningDecision) {
        guard ProcessInfo.processInfo.systemUptime >= remoteProtectedUntil else { return }
        traceLifecycle("listening_reaction_received")

        let now = ProcessInfo.processInfo.systemUptime
        debugPresentation("경청 수신 · request=\(decision.timing?.requestID.description ?? "local") emotion=\(decision.petEmotion) scope=\(decision.scope.rawValue) meaning=\(decision.meaning.rawValue) intent=\(decision.intent.rawValue) confidence=\(decision.confidence) intensity=\(decision.intensity) valid=\(decision.isValid)")
        guard isActive else {
            LatencyAudit.record("expression_rejected_inactive", request: decision.timing?.requestID)
            debugPresentation("표시 거부 · controller 비활성")
            return
        }
        guard now <= (decision.validUntil ?? .infinity) else {
            listeningReactionStatus = "표시 보류 · 판단 유효 시간 만료"
            return
        }
        if decision.isValid, decision.scope != .story || decision.meaning != .clear
            || decision.confidence < 0.7 || decision.intent == .deferReaction {
            cancelStoryNod()
        }
        if decision.isValid, decision.scope == .story, decision.meaning == .clear,
           decision.confidence >= 0.7,
           decision.intent == .listen || decision.storyEmotion != nil,
           let utteranceID = decision.utteranceID {
            if let active = storyReactionAfterNod {
                if active.utteranceID == utteranceID {
                    // A final revision replaces the reaction without repeating the nod.
                    storyReactionAfterNod = decision
                } else {
                    queueListeningReaction(decision, at: now)
                }
                return
            }
            if hasTimedSpeechNod, !noddedStoryUtterances.contains(utteranceID) {
                noddedStoryUtterances.append(utteranceID)
                if noddedStoryUtterances.count > 128 { noddedStoryUtterances.removeFirst() }
            }
            if speechIsActive, !noddedStoryUtterances.contains(utteranceID) {
                guard !isReacting, displayedEmotion == .idle, !isTransitioning,
                      now >= max(attentionProtectedUntil, careProtectedUntil) else {
                    queueListeningReaction(decision, at: now)
                    return
                }
                presentImmediately(.action(.nod))
                storyReactionAfterNod = decision
                noddedStoryUtterances.append(utteranceID)
                if noddedStoryUtterances.count > 128 { noddedStoryUtterances.removeFirst() }
                listeningReactionStatus = "이야기 경청 · 끄덕임 후 표정 표시"
                return
            }
        }
        guard decision.isValid, let intent = decision.expressiveIntent, let emotion = decision.storyEmotion else {
            listeningReactionStatus = decision.nonExpressiveStatus
            // A newer deferred result must not replay a pending neutral nod.
            if decision.isValid, listeningIntent == nil {
                listeningReactionTask?.cancel()
                listeningReactionTask = nil
            }
            if decision.isValid, decision.scope == .story { cancelPendingListeningReaction() }
            if decision.isValid, decision.scope == .story, decision.meaning == .clear,
               decision.confidence >= 0.7, decision.intent == .listen {
                cancelListeningReaction(duration: 0.35)
                listeningIntent = nil
                updateAttention()
                updateListeningGaze()
                listeningReactionStatus = "중립 경청 · 시선 반응"
                if let timing = decision.timing {
                    lastPresentedListeningRequestID = timing.requestID
                    listeningFeedbackTiming = timing.summary(displayedAt: now)
                }
                // Keep the pose available while its weight fades to neutral.
                listeningReactionTask = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(self?.reducesMotion == true ? 0 : 350)) } catch { return }
                    guard let self, self.isActive else { return }
                    self.listeningEmotion = nil
                    self.listeningSourcePose = nil
                    self.updateAttention()
                    let cueAt = ProcessInfo.processInfo.systemUptime
                    let alreadyNodded = decision.utteranceID.map { self.noddedStoryUtterances.contains($0) } ?? false
                    if !alreadyNodded, cueAt <= (decision.validUntil ?? .infinity), self.requestListeningNod(at: cueAt) {
                        self.listeningReactionStatus = "중립 경청 · 시선·끄덕임 반응"
                    }
                }
            }
            return
        }
        guard !isReacting, displayedEmotion == .idle, !isTransitioning,
              !defersListeningReactionsDuringSpeech || !speechIsActive,
              now >= attentionProtectedUntil else {
            queueListeningReaction(decision, at: now)
            return
        }
        cancelPendingListeningReaction()
        // Repeated cues are throttled; a changed emotion replaces the old cue.
        guard emotion != listeningEmotion || listeningIntent == nil || now - lastListeningReactionAt >= 3 else {
            listeningReactionStatus = "표시 보류 · 같은 경청 반응 반복 간격 (3초)"
            return
        }
        // Replace an existing cue without first dropping its visible weight.
        listeningReactionTask?.cancel()
        listeningReactionTask = nil
        if listeningReactionWeight > 0, let previous = listeningEmotion {
            // Snapshot an interrupted morph so another feeling can replace it
            // without jumping through neutral or restarting the old expression.
            let progress = reducesMotion ? 1 : min(max((now - listeningTransitionStartedAt) / 0.2, 0), 1)
            listeningSourcePose = (listeningSourcePose ?? EyePose(emotion: previous))
                .interpolated(to: EyePose(emotion: previous), progress: progress)
        } else {
            listeningSourcePose = nil
        }
        listeningTransitionStartedAt = now
        listeningTransitionProgress = listeningSourcePose == nil || reducesMotion ? 1 : 0
        // Publish the expression immediately. Existing blink/nod animations
        // finish independently; do not hold the AI result behind an optional cue.
        LatencyAudit.record("expression_animation_start", at: now, request: decision.timing?.requestID)
        lastListeningReactionAt = now
        listeningIntent = intent
        listeningEmotion = emotion
        listeningVoiceCueID &+= 1
        listeningReactionStatus = "표시 중 · \(emotion.modelName)"
        if let timing = decision.timing {
            lastPresentedListeningRequestID = timing.requestID
            listeningFeedbackTiming = timing.summary(displayedAt: now)
        }
        attentionReleaseTask?.cancel()
        withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.2)) {
            attentionWeight = 1
            listeningReactionWeight = 1
            listeningTransitionProgress = 1
        }
        onEmotionVoiceRequested?(emotion)
        // Speech reactions use a separate eye layer, but must also reach BLE.
        // Send only after presentation guards accept the reaction. A previous
        // hardware-origin care action must not suppress this new speech event.
        debugPresentation("BLE 요청 · source=story emotion=\(emotion.modelName) request=\(decision.timing?.requestID.description ?? "local")")
        requestHardwareExpression(.emotion(emotion))
        listeningReactionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(self?.speechIsActive == true ? 1.2 : (intent == .surprise ? 1.0 : 1.6))) } catch { return }
            // Let a following clause finish while preserving visible empathy.
            // Neutral model decisions release it sooner; the bound prevents a
            // worried expression persisting through an indefinitely long story.
            while let self, self.isActive,
                  self.speechIsActive || self.awaitingReaction,
                  ProcessInfo.processInfo.systemUptime - now < EmotionTiming.decisionLifetime {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            guard let self, self.isActive else { return }
            withAnimation(.easeInOut(duration: self.reducesMotion ? 0 : 0.25)) {
                self.listeningReactionWeight = 0
            }
            self.listeningReactionStatus = "표시 완료 · 경청으로 복귀"
            self.updateAttention()
        }
    }

    private func queueListeningReaction(_ decision: ListeningDecision, at now: TimeInterval) {
        cancelPendingListeningReaction()
        var pending = decision
        pending.validUntil = min(decision.validUntil ?? now + EmotionTiming.decisionLifetime,
                                 now + EmotionTiming.decisionLifetime)
        pendingListeningReaction = pending
        debugPresentation("대기 조건 · reacting=\(isReacting) displayed=\(displayedEmotion.modelName) transitioning=\(isTransitioning) protectionRemaining=\(max(0, attentionProtectedUntil - now))")
        listeningReactionStatus = "표시 대기 · 직접 반응 종료 후 최신 경청 반응 표시"
        pendingListeningTask = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    guard let self, self.isActive, let current = self.pendingListeningReaction else { return }
                    let time = ProcessInfo.processInfo.systemUptime
                    guard time <= (current.validUntil ?? time) else {
                        self.cancelPendingListeningReaction()
                        self.listeningReactionStatus = "대기 반응 만료 · 최신 발화 대기"
                        return
                    }
                    if !self.isReacting, self.displayedEmotion == .idle, !self.isTransitioning,
                       !self.defersListeningReactionsDuringSpeech || !self.speechIsActive
                        || (current.scope == .story && current.utteranceID.map { !self.noddedStoryUtterances.contains($0) } == true),
                       time >= self.attentionProtectedUntil {
                        self.pendingListeningReaction = nil
                        self.pendingListeningTask = nil
                        self.presentListeningReaction(current)
                        return
                    }
                    try await Task.sleep(for: .milliseconds(50))
                }
            } catch { /* A newer feeling, correction, direct action or stop took over. */ }
        }
    }

    private func cancelPendingListeningReaction() {
        pendingListeningTask?.cancel()
        pendingListeningTask = nil
        pendingListeningReaction = nil
    }

    private func cancelListeningReaction(duration: TimeInterval = 0.12) {
        listeningReactionTask?.cancel()
        listeningReactionTask = nil
        withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : duration)) {
            listeningReactionWeight = 0
        }
    }

    @discardableResult
    private func requestListeningNod(at now: TimeInterval) -> Bool {
        guard isActive, winkTask == nil, !reducesMotion, !socialCueIsRunning, !ordinaryBlinkIsRunning,
              !isTransitioning, !isReacting, listeningReactionWeight == 0,
              gazeLockWeight < 0.5, now >= attentionProtectedUntil,
              now - lastBlinkAt >= 0.5, now - lastAcknowledgementAt >= 3 else { return false }
        socialTask?.cancel()
        socialGeneration &+= 1
        let token = socialGeneration
        socialCueIsRunning = true
        lastAcknowledgementAt = now
        listeningCues.didPerform(at: now)
        socialTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.socialGeneration == token { self.socialCueIsRunning = false } }
            do {
                withAnimation(.easeInOut(duration: 0.18)) { self.listeningNodOffset = 6 }
                try await Task.sleep(for: .milliseconds(180))
                try Task.checkCancellation()
                withAnimation(.easeInOut(duration: 0.26)) { self.listeningNodOffset = 0 }
                try await Task.sleep(for: .milliseconds(260))
            } catch { }
        }
        return true
    }

    /// Cancel only the unpublished decision; retain the currently visible pose.
    private func interruptPendingExpression() {
        guard pendingExpression != nil,
              ProcessInfo.processInfo.systemUptime >= attentionProtectedUntil else { return }
        pendingExpression = nil
        isReacting = displayedEmotion != .idle
        invalidateCurrentSequence()
        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: reducesMotion ? 0 : 0.2, curve: .easeOut)
        if displayedEmotion == .idle {
            beginIdleBlinkLoop()
        } else {
            // The replaced sequence owned the old expression's neutral return.
            // Restore that return without replaying its entry, sound or command.
            let token = generation
            let emotion = displayedEmotion
            presentationTask = Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.sleep(3.2, token: token)
                    let start = self.clock.now
                    try await self.performExitTransition(
                        emotion: emotion, startedAt: start,
                        deadline: start.advanced(by: .seconds(BlinkSwapMotionSpec.emotionToIdle.totalDuration)),
                        token: token)
                    self.resetTransientState()
                    self.beginIdleBlinkLoop(reusing: token)
                } catch { }
            }
        }
    }

    func setAwaitingReaction(_ awaiting: Bool) {
        guard awaitingReaction != awaiting else { return }
        awaitingReaction = awaiting
        if speechIsActive || listeningGazeWeight > 0 { updateListeningGaze() }
        // Hand-only interpretation must not steal attention from the hand.
        if speechIsActive || attentionWeight > 0 { updateAttention() }
    }

    private func updateAttention() {
        attentionReleaseTask?.cancel()
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if speechIsActive || awaitingReaction {
            withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.16)) {
                attentionWeight = now < attentionProtectedUntil ? 0 : 1
            }
        }
        guard !speechIsActive, !awaitingReaction, listeningReactionWeight == 0 else { return }
        attentionReleaseTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.6)) }
            catch { return }
            guard let self, self.isActive, !self.speechIsActive, !self.awaitingReaction else { return }
            withAnimation(.easeInOut(duration: self.reducesMotion ? 0 : 0.35)) { self.attentionWeight = 0 }
        }
    }

    /// Pupil-only receipt cue. No eyelid, emotion, audio, or motor judgement.
    private func updateListeningGaze() {
        guard isActive else { return }
        listeningGazeReleaseTask?.cancel()
        if listeningGazeWeight == 0 { LatencyAudit.record("listening_gaze_animation_start") }
        withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.16)) { listeningGazeWeight = 1 }
        guard !speechIsActive, !awaitingReaction else { return }
        listeningGazeReleaseTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard let self, self.isActive, !self.speechIsActive, !self.awaitingReaction else { return }
            withAnimation(.easeInOut(duration: self.reducesMotion ? 0 : 0.35)) { self.listeningGazeWeight = 0 }
        }
    }

    /// A silent one-eye gesture; speech recognition stays active throughout.
    func presentWink() {
        guard ProcessInfo.processInfo.systemUptime >= remoteProtectedUntil else { return }
        LatencyAudit.record("wink_received")
        guard isActive else {
            LatencyAudit.record("wink_rejected_inactive")
            return
        }
        pendingWinkCount += 1
        guard winkTask == nil else { return }
        cancelSocialCue()
        winkTask = Task { [weak self] in
            guard let self else { return }
            do {
                while self.pendingWinkCount > 0 {
                    // A closed expression cannot show a one-eye closure. Retain
                    // the request through its normal return instead of dropping it
                    // after speech has already reported that the wink was handled.
                    while self.ordinaryBlinkIsRunning || self.isTransitioning || self.displayedEmotion.isClosedExpression {
                        try await Task.sleep(for: .milliseconds(20))
                    }
                    try Task.checkCancellation()
                    guard self.isActive else {
                        self.winkTask = nil
                        return
                    }
                    self.pendingWinkCount -= 1
                    LatencyAudit.record("wink_animation_start")
                    withAnimation(.easeIn(duration: self.reducesMotion ? 0 : 0.1)) { self.winkProgress = 1 }
                    try await Task.sleep(for: .milliseconds(220))
                    try Task.checkCancellation()
                    withAnimation(.easeOut(duration: self.reducesMotion ? 0 : 0.18)) { self.winkProgress = 0 }
                    try await Task.sleep(for: .milliseconds(180))
                    try Task.checkCancellation()
                    self.recordCompletedBlink()
                    LatencyAudit.record("wink_animation_complete")
                }
                self.winkTask = nil
            } catch { /* Lifecycle or a direct expression canceled this wink. */ }
        }
    }

    private func cancelWink() {
        if winkTask != nil { LatencyAudit.record("wink_cancelled") }
        pendingWinkCount = 0
        winkTask?.cancel()
        winkTask = nil
        winkProgress = 0
    }

    /// Reuses the existing expression commit and BLE callback for a manual watch tap.
    func cancelRemoteExpression() {
        let wasActive = isActive
        stop(reason: "watch_cancel")
        if wasActive { start(reducesMotion: reducesMotion) }
    }

    func presentRemoteExpression(_ request: CharacterExpressionRequest) {
        careProtectedUntil = 0
        remoteProtectedUntil = ProcessInfo.processInfo.systemUptime
            + max(4.6, EyeMotionSpec.spec(for: request.eyeEmotion).totalDuration) + 0.5
        isPresentingRemote = true
        defer { isPresentingRemote = false }
        presentImmediately(request)
    }

    /// A physical fall interrupts other reactions but never requests body motion.
    /// The existing hardware suppression also covers the automatic return blink.
    func presentFallReaction() {
        careProtectedUntil = 0
        remoteProtectedUntil = 0
        presentImmediately(.action(.dizzy), fromHardware: true)
    }

    func presentImmediateEmotion(_ emotion: Emotion, fromHardware: Bool = false) {
        presentImmediately(.emotion(emotion), fromHardware: fromHardware)
    }

    func presentImmediately(
        _ request: CharacterExpressionRequest,
        fromHardware: Bool = false
    ) {
        guard ProcessInfo.processInfo.systemUptime >= careProtectedUntil else { return }
        attentionProtectedUntil = ProcessInfo.processInfo.systemUptime + 2
        immediateAttentionTask?.cancel()
        withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.12)) { attentionWeight = 0 }
        present(request, fromHardware: fromHardware)
        immediateAttentionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard let self, self.isActive else { return }
            if self.speechIsActive { self.updateAttention() }
        }
    }

    func acknowledgeEmotion(_ emotion: Emotion) {
        guard emotion == displayedEmotion, emotion != .idle, emotion != .questioned,
              emotion != .dizzy, !emotion.isClosedExpression else { return }
        guard !speechIsActive else { return }
        requestSocialBlink(depth: emotion == .happy || emotion == .greeting ? 0.30 : 0.24)
    }

    private func cancelSocialCue(preservingBlink: Bool = false) {
        let inherited = socialBlinkProgress
        socialGeneration &+= 1
        socialTask?.cancel()
        socialTask = nil
        socialCueIsRunning = false
        socialBlinkProgress = 0
        withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : 0.12)) { listeningNodOffset = 0 }
        isAcknowledging = false
        if preservingBlink { blinkProgress = max(blinkProgress, inherited) }
    }

    private func requestSocialBlink(depth: CGFloat, delay: TimeInterval = 0) {
        let now = ProcessInfo.processInfo.systemUptime
        guard isActive, winkTask == nil, !socialCueIsRunning, gazeLockWeight < 0.5,
              now >= attentionProtectedUntil, now - lastAcknowledgementAt >= 1 else { return }
        socialTask?.cancel()
        socialGeneration &+= 1
        let cueGeneration = socialGeneration
        socialTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.socialGeneration == cueGeneration { self.socialCueIsRunning = false }
            }
            do {
                if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
                try Task.checkCancellation()
                guard self.isActive, self.gazeLockWeight < 0.5, !self.isTransitioning,
                      !self.ordinaryBlinkIsRunning, !self.socialCueIsRunning,
                      ProcessInfo.processInfo.systemUptime - self.lastBlinkAt >= (depth == 1 ? 2 : 0.5),
                      depth < 1 || !self.speechIsActive else { return }
                self.socialCueIsRunning = true
                self.lastAcknowledgementAt = ProcessInfo.processInfo.systemUptime
                self.isAcknowledging = depth < 1
                let close = depth == 1 ? self.blinkSpec.closeDuration : 0.10
                let hold = depth == 1 ? self.blinkSpec.closedHoldDuration : 0.015
                let open = depth == 1 ? self.blinkSpec.openDuration : 0.20
                if depth == 1 { self.blinkCloseReadyAt = ProcessInfo.processInfo.systemUptime + close }
                if !self.reducesMotion {
                    withAnimation(.easeIn(duration: close)) { self.socialBlinkProgress = depth }
                    try await Task.sleep(for: .seconds(close + hold))
                    try Task.checkCancellation()
                    withAnimation(.easeOut(duration: open)) { self.socialBlinkProgress = 0 }
                    try await Task.sleep(for: .seconds(open))
                    try Task.checkCancellation()
                }
                // A small eye cue also postpones an overdue natural blink.
                self.recordCompletedBlink()
            } catch { /* A semantic transition or lifecycle change took over. */ }
        }
    }

    func updateGazePhase(_ phase: GazeMotion.Phase) {
        gazePhase = phase
        guard isIdleBlinking else { return }
        idleBlinkScheduler.observe(
            phase,
            at: ProcessInfo.processInfo.systemUptime,
            blinkAfterSettling: Double.random(in: 0 ... 1) < 0.15,
            settlingDelay: Double.random(in: 0.18 ... 0.35)
        )
    }

    func stop(reason: String = "unspecified", file: StaticString = #fileID, line: UInt = #line) {
        remoteProtectedUntil = 0
        speechNodTask?.cancel()
        speechNodTask = nil
        hasTimedSpeechNod = false
        storyReactionAfterNod = nil
        noddedStoryUtterances.removeAll()
        traceLifecycle("stop_\(reason)", file: file, line: line)
        LatencyAudit.record("eye_screen_stopped")
        listeningGazeReleaseTask?.cancel()
        listeningGazeReleaseTask = nil
        listeningGazeWeight = 0
        listeningSoundPolicy = ListeningSoundPolicy()
        listeningUtteranceConfirmed = false
        cancelPendingListeningReaction()
        cancelWink()
        careProtectedUntil = 0
        isActive = false
        presenceTask?.cancel()
        presenceTask = nil
        cancelListeningReaction()
        listeningIntent = nil
        listeningEmotion = nil
        listeningSourcePose = nil
        listeningTransitionProgress = 1
        listeningTransitionStartedAt = -.infinity
        listeningCues = ListeningCueScheduler()
        lastPresentedListeningRequestID = nil
        listeningFeedbackTiming = "아직 표시한 경청 반응이 없어요."
        lastListeningReactionAt = -.infinity
        pendingExpression = nil
        attentionReleaseTask?.cancel()
        cancelSocialCue()
        immediateAttentionTask?.cancel()
        speechIsActive = false
        speechIrisScale = 1
        awaitingReaction = false
        attentionProtectedUntil = 0
        attentionWeight = 0
        socialBlinkProgress = 0
        isAcknowledging = false
        lastBlinkAt = -.infinity
        lastAcknowledgementAt = -.infinity
        sourcePose = EyePose(emotion: .idle)
        invalidateCurrentSequence()
        resetTransientState()
        publishDisplayedEmotion(.idle)
        transitionProgress = 0
        idleBlinkScheduler = IdleBlinkScheduler()
        gazePhase = .searching
        isReacting = false
        lastEngagementAt = ProcessInfo.processInfo.systemUptime
    }

    func presentEmotion(_ emotion: Emotion, fromHardware: Bool = false) {
        present(.emotion(emotion), fromHardware: fromHardware)
    }

    /// 눈 표정과 BLE 명령을 한 세대의 표현 요청으로 커밋합니다.
    func present(
        _ request: CharacterExpressionRequest,
        fromHardware: Bool = false
    ) {
        guard isPresentingRemote || ProcessInfo.processInfo.systemUptime >= remoteProtectedUntil else { return }
        let emotion = request.eyeEmotion
        debugPresentation("직접 표정 수신 · emotion=\(emotion.modelName)")
        guard ProcessInfo.processInfo.systemUptime >= careProtectedUntil else {
            debugPresentation("표시 거부 · 돌봄 표정 보호 중 · remaining=\(careProtectedUntil - ProcessInfo.processInfo.systemUptime)")
            return
        }
        storyReactionAfterNod = nil
        cancelPendingListeningReaction()
        cancelWink()
        if !isActive {
            traceLifecycle("direct_emotion_reactivate_\(emotion.modelName)")
            isActive = true
        }
        beginPresenceLoop()
        cancelListeningReaction()
        isReacting = true
        lastEngagementAt = ProcessInfo.processInfo.systemUptime

        suppressesHardwareOutput = fromHardware
        usesEatingSound = fromHardware && emotion == .happy
        let currentPose = sampledPose()
        invalidateCurrentSequence()
        sourcePose = currentPose
        transitionProgress = 0
        cancelSocialCue(preservingBlink: true)
        pendingExpression = request
        if request == .action(.nod) {
            pendingExpression = nil
            let token = generation
            // Commit once at the start of the existing action trigger path.
            requestHardwareExpression(request, fromHardware: fromHardware)
            let startedAt = clock.now
            let previousEmotion = displayedEmotion
            presentationTask = Task { [weak self] in
                await self?.runNodSequence(token: token, startedAt: startedAt,
                                          returningTo: currentPose, emotion: previousEmotion)
            }
            return
        }
        let startedAt = clock.now
        logTimeline(event: "emotion_requested", emotion: emotion, source: .explicitRequest)
        // Preserve the current expression and eyelid position until closed,
        // including when a new request interrupts an in-flight blink.

        let token = generation
        let spec = EyeMotionSpec.spec(for: emotion)
        let deadline = startedAt.advanced(by: .seconds(spec.totalDuration))
        presentationTask = Task { [weak self] in
            await self?.runEmotionSequence(
                emotion: emotion,
                spec: spec,
                token: token,
                deadline: deadline,
                idleDestination: request == .action(.offerHand) ? .idle : nil
            )
        }
    }

    /// Mirrors firmware's 320+60 / 360+60 ms beats twice, then 400 ms neutral.
    /// Move the eyelid covers; show Closed Down Fast only at full closure.
    private func runNodSequence(
        token: UInt64,
        startedAt: ContinuousClock.Instant,
        returningTo pose: EyePose,
        emotion: Emotion
    ) async {
        do {
            try ensureCurrent(token)
            isTransitioning = true
            blinkProgress = 0
            sourcePose = pose
            publishDisplayedEmotion(emotion)
            transitionProgress = 0
            let blink = BlinkSwapMotionSpec.nod
            blinkPresentationPhase = .nod
            for beat in [0.0, 0.8] {
                let closeStart = startedAt.advanced(by: .seconds(beat + 0.24))
                let closedAt = closeStart.advanced(by: .seconds(blink.closeDuration))
                let openStart = closedAt.advanced(by: .seconds(blink.closedHoldDuration))
                let openedAt = openStart.advanced(by: .seconds(blink.openDuration))
                try await sleep(until: closeStart, token: token)
                animateBlink(to: 1, duration: remainingDuration(until: closedAt, maximum: blink.closeDuration), curve: .easeIn)
                try await sleep(until: closedAt, token: token)
                try await sleep(until: openStart, token: token)
                animateBlink(to: 0, duration: remainingDuration(until: openedAt, maximum: blink.openDuration), curve: .easeOut)
                try await sleep(until: openedAt, token: token)
                recordCompletedBlink()
            }
            try await sleep(until: startedAt.advanced(by: .seconds(2)), token: token)
            publishDisplayedEmotion(restingEmotion)
            sourcePose = EyePose(emotion: restingEmotion)
            transitionProgress = 1
            isTransitioning = false
            resetTransientState()
            beginIdleBlinkLoop(reusing: token)
            if let decision = pendingListeningReaction ?? storyReactionAfterNod {
                storyReactionAfterNod = nil
                presentListeningReaction(decision)
            }
        } catch { /* A newer expression or lifecycle event owns the eyes. */ }
    }

    private func runEmotionSequence(
        emotion: Emotion,
        spec: EyeMotionSpec,
        token: UInt64,
        deadline: ContinuousClock.Instant,
        idleDestination: Emotion?
    ) async {
        do {
            try ensureCurrent(token)
            if emotion == .questioned {
                withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.16)) { gazeLockWeight = 1 }
            }
            if emotion == .idle {
                try await performExplicitIdleTransition(
                    destination: idleDestination,
                    deadline: deadline,
                    token: token
                )
                resetTransientState()
                beginIdleBlinkLoop(reusing: token)
                return
            }

            try await performEnterTransition(emotion: emotion, spec: spec, token: token)

            if emotion == .questioned {
                // Deliberate two blinks, then four uninterrupted seconds of
                // looking. Ordinary/social blinks cannot enter this sequence.
                try await sleep(0.22, token: token)
                try await performBlink(token: token)
                let holdDeadline = clock.now.advanced(by: .seconds(4))
                try await sleep(until: holdDeadline, token: token)
                let exitStart = clock.now
                try await performExitTransition(
                    emotion: emotion, startedAt: exitStart,
                    deadline: exitStart.advanced(by: .seconds(BlinkSwapMotionSpec.emotionToIdle.totalDuration)),
                    token: token
                )
                resetTransientState()
                beginIdleBlinkLoop(reusing: token)
                return
            }

            if spec.includesTensionJitter, !reducesMotion {
                try await performTensionJitter(token: token)
            }

            let exitSwapSpec = BlinkSwapMotionSpec.emotionToIdle
            let exitStartedAt = deadline.advanced(
                by: .seconds(-exitSwapSpec.totalDuration)
            )
            let preferredBlinkDeadline = exitStartedAt.advanced(
                by: .seconds(-spec.finalHoldDuration)
            )

            try await sleep(
                spec.fullyPresentedDuration,
                noLaterThan: preferredBlinkDeadline,
                token: token
            )

            let blinkCount = Int.random(in: spec.emotionBlinkCount)
            for index in 0 ..< blinkCount {
                guard canFitBlink(before: preferredBlinkDeadline) else { break }
                try await performOptionalBlink(token: token)

                if index < blinkCount - 1 {
                    let intervalRange = spec.emotionBlinkInterval
                        ?? blinkSpec.emotionBlinkInterval
                    let interval = Double.random(in: intervalRange)
                    guard canFit(
                        duration: interval + blinkDuration + optionalBlinkSchedulingMargin,
                        before: preferredBlinkDeadline
                    ) else { break }
                    let nextBlinkAt = clock.now.advanced(by: .seconds(interval))
                    try await sleep(until: nextBlinkAt, token: token)
                }
            }

            tensionOffsetX = 0
            try await sleep(until: exitStartedAt, token: token)
            try await performExitTransition(
                emotion: emotion,
                startedAt: exitStartedAt,
                deadline: deadline,
                token: token
            )

            resetTransientState()
            beginIdleBlinkLoop(reusing: token)
        } catch {
            // Cancellation is the expected interruption path. A stale sequence
            // must never publish Idle after a newer emotion has begun.
        }
    }

    private func performExplicitIdleTransition(
        destination: Emotion?,
        deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        let spec = BlinkSwapMotionSpec.explicitIdle
        let startedAt = deadline.advanced(by: .seconds(-spec.totalDuration))
        try await performTimedIdleBlinkSwap(
            sourceEmotion: .idle,
            eventSource: .explicitRequest,
            spec: spec,
            startedAt: startedAt,
            deadline: deadline,
            token: token,
            destination: destination
        )
    }

    private func performExitTransition(
        emotion: Emotion,
        startedAt: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        try ensureCurrent(token)
        if !emotion.isClosedExpression {
            try await performTimedIdleBlinkSwap(sourceEmotion: emotion, eventSource: .automaticCompletion,
                                               spec: .emotionToIdle, startedAt: startedAt,
                                               deadline: deadline, token: token)
            return
        }
        // An already closed expression only opens; do not close it again.
        isTransitioning = true
        cancelSocialCue(preservingBlink: true)
        blinkProgress = 1
        usesEatingSound = false
        publishClosedPose(restingEmotion)
        if restingEmotion == .idle { soundCueEmotion = .idle; soundCueID &+= 1 }
        else { requestHardwareExpression(.emotion(restingEmotion), fromHardware: suppressesHardwareOutput) }
        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: remainingDuration(until: deadline, maximum: 0.42), curve: .easeOut)
        try await sleep(until: deadline, token: token)
        blinkProgress = 0
        isTransitioning = false
        recordCompletedBlink()
    }

    /// Expression geometry changes in one frame, exclusively behind closed lids.
    private func publishClosedPose(_ emotion: Emotion) {
        // The BLE motion and voice cue start on the same semantic beat as the
        // eye pose. A superseded decision never reaches the physical character.
        let requestedExpression = pendingExpression
        pendingExpression = nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sourcePose = EyePose(emotion: emotion)
            publishDisplayedEmotion(emotion)
            transitionProgress = 1
            tensionOffsetX = 0
        }
        if let requestedExpression {
            handleExpressionEvent(requestedExpression, emotion: emotion, source: .explicitRequest)
        }
    }

    private func performTimedIdleBlinkSwap(
        sourceEmotion: Emotion,
        eventSource: EmotionEventSource,
        spec: BlinkSwapMotionSpec,
        startedAt: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant,
        token: UInt64,
        destination: Emotion? = nil
    ) async throws {
        let closeEndedAt = startedAt.advanced(by: .seconds(spec.closeDuration))
        let idlePublishedAt = closeEndedAt.advanced(
            by: .seconds(spec.closedHoldDuration)
        )

        try ensureCurrent(token)
        cancelSocialCue(preservingBlink: true)
        logTimeline(
            event: "exit_transition_started",
            emotion: sourceEmotion,
            source: eventSource
        )

        isTransitioning = true
        blinkPresentationPhase = .generalClosing
        animateBlink(
            to: 1,
            duration: remainingDuration(until: closeEndedAt, maximum: spec.closeDuration),
            curve: .easeIn
        )
        try await sleep(until: closeEndedAt, token: token)
        try await sleep(until: idlePublishedAt, token: token)

        try ensureCurrent(token)
        blinkProgress = 1
        usesEatingSound = false
        let publishedEmotion = destination ?? restingEmotion
        publishClosedPose(publishedEmotion)
        if publishedEmotion == .idle { soundCueEmotion = .idle; soundCueID &+= 1 }
        else { requestHardwareExpression(.emotion(publishedEmotion), fromHardware: suppressesHardwareOutput) }
        logTimeline(
            event: "idle_configuration_published",
            emotion: .idle,
            source: eventSource
        )

        blinkPresentationPhase = .generalOpening
        animateBlink(
            to: 0,
            duration: remainingDuration(until: deadline, maximum: spec.openDuration),
            curve: .easeOut
        )
        try await sleep(until: deadline, token: token)
        blinkProgress = 0
        isTransitioning = false
        recordCompletedBlink()
        logTimeline(
            event: "exit_opening_completed",
            emotion: .idle,
            source: eventSource
        )
    }

    private func performEnterTransition(
        emotion: Emotion,
        spec: EyeMotionSpec,
        token: UInt64
    ) async throws {
        try ensureCurrent(token)
        isTransitioning = true
        switch spec.enterTransitionStyle {
        case .closeEyes:
            animateBlink(to: 1, duration: spec.enterDuration, curve: spec.enterCurve)
            try await sleep(spec.enterDuration, token: token)
            publishClosedPose(emotion)
            blinkProgress = 0
            soundCueEmotion = emotion
            soundCueID &+= 1
            if emotion != .idle { onEmotionVoiceRequested?(emotion) }
            recordCompletedBlink()
        case let .blinkSwap(configuredSpec):
            try await performBlinkSwap(spec: configuredSpec, token: token) {
                self.publishClosedPose(emotion)
                self.soundCueEmotion = emotion
                self.soundCueID &+= 1
                if emotion != .idle { self.onEmotionVoiceRequested?(emotion) }
            }
        }
        isTransitioning = false
    }

    private func sampledPose() -> EyePose { sourcePose }

    private func performBlinkSwap(
        spec: BlinkSwapMotionSpec,
        token: UInt64,
        swapConfiguration: () -> Void
    ) async throws {
        // A single shared blinkProgress keeps both eyes fully synchronized. The
        // geometry and BLE-visible emotion switch only while both eyes are closed.
        blinkPresentationPhase = .generalClosing
        if sourcePose.closed >= 0.999 {
            blinkProgress = 1
        } else if blinkProgress >= 0.999 {
            // Another blink already started closing. Finish that same closure
            // before swapping; its target value alone does not mean it is shut.
            try await sleep(max(0, blinkCloseReadyAt - ProcessInfo.processInfo.systemUptime), token: token)
        } else {
            animateBlink(to: 1, duration: spec.closeDuration, curve: .easeIn)
            try await sleep(spec.closeDuration, token: token)
        }
        try await sleep(spec.closedHoldDuration, token: token)

        try ensureCurrent(token)
        blinkProgress = 1
        swapConfiguration()

        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: spec.openDuration, curve: .easeOut)
        try await sleep(spec.openDuration, token: token)
        recordCompletedBlink()
    }

    private func beginIdleBlinkLoop(reusing token: UInt64? = nil) {
        guard isActive, displayedEmotion == restingEmotion else { return }
        let activeToken = token ?? generation

        isIdleBlinking = true
        idleBlinkScheduler.scheduleIfNeeded(
            at: ProcessInfo.processInfo.systemUptime,
            interval: Double.random(in: blinkSpec.idleInterval)
        )
        presentationTask = Task { [weak self] in
            guard let self else { return }
            do {
                while self.isCurrent(activeToken), self.displayedEmotion == self.restingEmotion {
                    if self.idleBlinkScheduler.shouldBlink(
                        at: ProcessInfo.processInfo.systemUptime, phase: self.gazePhase
                    ), self.winkTask == nil, !self.socialCueIsRunning, self.listeningReactionWeight == 0 {
                        try await self.performBlink(token: activeToken)
                    } else {
                        // Scheduling uses wall time even with Reduce Motion enabled.
                        try await Task.sleep(for: .milliseconds(50))
                    }
                }
            } catch {
                // A new emotion or an explicit stop cancels the Idle loop.
            }
        }
    }

    private func performBlink(token: UInt64) async throws {
        try ensureCurrent(token)
        let motion = currentBlinkSpec
        ordinaryBlinkIsRunning = true
        defer { if generation == token { ordinaryBlinkIsRunning = false } }

        blinkPresentationPhase = .generalClosing
        animateBlink(to: 1, duration: motion.closeDuration, curve: .easeIn)
        try await sleep(motion.closeDuration, token: token)
        try await sleep(motion.closedHoldDuration, token: token)

        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: motion.openDuration, curve: .easeOut)
        try await sleep(motion.openDuration, token: token)
        recordCompletedBlink()
    }

    private func recordCompletedBlink() {
        lastBlinkAt = ProcessInfo.processInfo.systemUptime
        idleBlinkScheduler.didBlink(
            at: ProcessInfo.processInfo.systemUptime,
            nextInterval: Double.random(in: currentBlinkSpec.idleInterval)
        )
    }

    private var currentBlinkSpec: BlinkMotionSpec {
        let quiet = ProcessInfo.processInfo.systemUptime - lastEngagementAt
        let sleepy = quiet >= 45 && gazePhase == .searching && !speechIsActive && !awaitingReaction
        return blinkSpec.adjusted(for: sleepy ? .sleepy : (speechIsActive || awaitingReaction ? .attentive : .relaxed))
    }

    private func beginPresenceLoop() {
        guard presenceTask == nil else { return }
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                guard let self, self.isActive else { return }
                let now = ProcessInfo.processInfo.systemUptime
                if self.speechIsActive || self.awaitingReaction || self.gazePhase != .searching {
                    self.lastEngagementAt = now
                }
                if self.listeningCues.takeOpportunity(at: now) {
                    self.requestListeningNod(at: now)
                }
                if self.awaitingReaction, self.listeningUtteranceConfirmed,
                   !self.isReacting, !self.isTransitioning, self.winkTask == nil,
                   now >= self.attentionProtectedUntil,
                   self.listeningSoundPolicy.takeOpportunity(at: now) {
                    self.listeningSoundCueID &+= 1
                }
            }
        }
    }

    private func performOptionalBlink(token: UInt64) async throws {
        try ensureCurrent(token)
        guard winkTask == nil, !socialCueIsRunning, ProcessInfo.processInfo.systemUptime - lastBlinkAt >= 2 else { return }
        ordinaryBlinkIsRunning = true
        defer { if generation == token { ordinaryBlinkIsRunning = false } }

        let startedAt = clock.now
        let closeEndedAt = startedAt.advanced(by: .seconds(blinkSpec.closeDuration))
        let holdEndedAt = closeEndedAt.advanced(
            by: .seconds(blinkSpec.closedHoldDuration)
        )
        let openingEndedAt = holdEndedAt.advanced(
            by: .seconds(blinkSpec.openDuration)
        )

        blinkPresentationPhase = .generalClosing
        animateBlink(
            to: 1,
            duration: remainingDuration(
                until: closeEndedAt,
                maximum: blinkSpec.closeDuration
            ),
            curve: .linear
        )
        try await sleep(until: closeEndedAt, token: token)
        try await sleep(until: holdEndedAt, token: token)

        blinkPresentationPhase = .generalOpening
        animateBlink(
            to: 0,
            duration: remainingDuration(
                until: openingEndedAt,
                maximum: blinkSpec.openDuration
            ),
            curve: .linear
        )
        try await sleep(until: openingEndedAt, token: token)
        blinkProgress = 0
        recordCompletedBlink()
    }

    private var blinkDuration: TimeInterval {
        blinkSpec.closeDuration + blinkSpec.closedHoldDuration + blinkSpec.openDuration
    }

    private func canFitBlink(before deadline: ContinuousClock.Instant) -> Bool {
        canFit(
            duration: blinkDuration + optionalBlinkSchedulingMargin,
            before: deadline
        )
    }

    private func canFit(
        duration: TimeInterval,
        before deadline: ContinuousClock.Instant
    ) -> Bool {
        clock.now.advanced(by: .seconds(duration)) <= deadline
    }

    private func remainingDuration(
        until deadline: ContinuousClock.Instant,
        maximum: TimeInterval
    ) -> TimeInterval {
        let components = clock.now.duration(to: deadline).components
        let seconds = Double(components.seconds)
            + (Double(components.attoseconds) / 1_000_000_000_000_000_000)
        return min(max(seconds, 0), maximum)
    }

    private func performTensionJitter(token: UInt64) async throws {
        for offset in tensionSpec.designSpaceOffsets {
            try ensureCurrent(token)
            withAnimation(.easeInOut(duration: tensionSpec.stepDuration)) {
                tensionOffsetX = offset
            }
            try await sleep(tensionSpec.stepDuration, token: token)
        }
    }

    private func animateBlink(
        to progress: CGFloat,
        duration: TimeInterval,
        curve: EyeMotionCurve
    ) {
        if progress >= 0.999 {
            blinkCloseReadyAt = ProcessInfo.processInfo.systemUptime + (reducesMotion ? 0 : duration)
        }
        let updates = {
            self.blinkProgress = progress
        }

        if reducesMotion {
            updates()
        } else {
            withAnimation(animation(curve, duration: duration), updates)
        }
    }

    private func animation(
        _ curve: EyeMotionCurve,
        duration: TimeInterval
    ) -> Animation {
        switch curve {
        case .linear:
            .linear(duration: duration)
        case .easeIn:
            .easeIn(duration: duration)
        case .easeOut:
            .easeOut(duration: duration)
        case .easeInOut:
            .easeInOut(duration: duration)
        }
    }

    private func sleep(_ duration: TimeInterval, token: UInt64) async throws {
        let effectiveDuration = reducesMotion ? min(duration, 0.01) : duration
        try await Task.sleep(for: .seconds(effectiveDuration))
        try ensureCurrent(token)
    }

    private func sleep(
        _ duration: TimeInterval,
        noLaterThan deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        let effectiveDuration = reducesMotion ? min(duration, 0.01) : duration
        let requestedEnd = clock.now.advanced(by: .seconds(effectiveDuration))

        if requestedEnd < deadline {
            try await Task.sleep(for: .seconds(effectiveDuration))
            try ensureCurrent(token)
            return
        }

        try await sleep(until: deadline, token: token)
    }

    private func sleep(
        until deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        try ensureCurrent(token)
        if clock.now < deadline {
            try await clock.sleep(until: deadline)
        }
        try ensureCurrent(token)
    }

    private func ensureCurrent(_ token: UInt64) throws {
        try Task.checkCancellation()
        guard isCurrent(token) else { throw CancellationError() }
    }

    private func isCurrent(_ token: UInt64) -> Bool {
        isActive && generation == token && !Task.isCancelled
    }

    private func invalidateCurrentSequence() {
        ordinaryBlinkIsRunning = false
        withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : 0.2)) { gazeLockWeight = 0 }
        isTransitioning = false
        isIdleBlinking = false
        generation &+= 1
        presentationTask?.cancel()
        presentationTask = nil
    }

    private func resetTransientState() {
        isReacting = false
        withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : 0.2)) { gazeLockWeight = 0 }
        blinkProgress = 0
        blinkPresentationPhase = .generalClosing
        tensionOffsetX = 0
    }

    private func publishDisplayedEmotion(_ emotion: Emotion) {
        displayedEmotion = emotion
    }

    private func handleExpressionEvent(
        _ request: CharacterExpressionRequest,
        emotion: Emotion,
        source: EmotionEventSource
    ) {
        switch source {
        case .explicitRequest:
            debugPresentation("BLE 요청 · source=direct emotion=\(emotion.modelName) suppressed=\(suppressesHardwareOutput)")
            requestHardwareExpression(request, fromHardware: suppressesHardwareOutput)
        case .automaticCompletion:
            break
        }

        logTimeline(event: "emotion_committed", emotion: emotion, source: source)
    }

    /// 주먹질과 AI 이야기 표정은 같은 전송 콜백을 사용한다.
    /// 하드웨어에서 시작한 이벤트만 재전송을 막는다. 새 이야기 반응에는 적용하지 않는다.
    private func requestHardwareExpression(
        _ request: CharacterExpressionRequest,
        fromHardware: Bool = false
    ) {
        guard !fromHardware else { return }
        // An earlier story nod or emotion already acknowledged this speech.
        if speechIsActive {
            speechNodTask?.cancel()
            speechNodTask = nil
        }
        onExpressionRequested(request)
    }

    private func logTimeline(
        event: String,
        emotion: Emotion,
        source: EmotionEventSource
    ) {
#if DEBUG
        print(
            "[EyeTimeline] event=\(event) emotion=\(emotion.rawValue) " +
                "source=\(source) uptime=\(ProcessInfo.processInfo.systemUptime)"
        )
#endif
    }

    deinit {
        speechNodTask?.cancel()
        presentationTask?.cancel()
        socialTask?.cancel()
        attentionReleaseTask?.cancel()
        immediateAttentionTask?.cancel()
    }
}
