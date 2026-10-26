import Combine
import CoreGraphics
import SwiftUI

private enum OSOEmotionEventSource {
    case explicitRequest
    case automaticCompletion
}

@MainActor
final class OSOEmotionPresentationController: ObservableObject {
    @Published private(set) var displayedEmotion: OSOEmotion = .idle
    @Published private(set) var usesEatingSound = false
    private var suppressesHardwareOutput = false
    @Published private(set) var soundCueID: UInt64 = 0
    @Published private(set) var transitionProgress: CGFloat = 0
    @Published private(set) var blinkProgress: CGFloat = 0
    @Published private(set) var blinkPresentationPhase: OSOBlinkPresentationPhase = .generalClosing
    @Published private(set) var tensionOffsetX: CGFloat = 0
    @Published private(set) var sourcePose = OSOEyePose(emotion: .idle)
    @Published private(set) var attentionWeight: CGFloat = 0
    @Published private(set) var socialBlinkProgress: CGFloat = 0
    @Published private(set) var isAcknowledging = false
    @Published private(set) var gazeLockWeight: CGFloat = 0

    private var pendingExpression: OSOEmotion?
    private var speechIsActive = false
    private var awaitingReaction = false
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

    private let blinkSpec: OSOBlinkMotionSpec
    private let tensionSpec: OSOTensionMotionSpec
    private let onEmotionRequested: @MainActor (OSOEmotion) -> Void
    private let clock = ContinuousClock()
    private let optionalBlinkSchedulingMargin: TimeInterval = 0.03
    private var presentationTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var isActive = false
    private var reducesMotion = false
    private var gazePhase: OSOGazeMotion.Phase = .searching
    private var idleBlinkScheduler = OSOIdleBlinkScheduler()
    private var isIdleBlinking = false
    private var restingEmotion: OSOEmotion = .idle
    private var careProtectedUntil: TimeInterval = 0

    func presentCareEmotion(_ emotion: OSOEmotion, fromHardware: Bool = false) {
        // A newer direct care action may replace the previous one.
        careProtectedUntil = 0
        presentImmediateEmotion(emotion, fromHardware: fromHardware)
        careProtectedUntil = ProcessInfo.processInfo.systemUptime + OSOEyeMotionSpec.spec(for: emotion).totalDuration
    }

    /// Care state changes the baseline without interrupting an in-flight reaction.
    func setRestingEmotion(_ emotion: OSOEmotion) {
        guard restingEmotion != emotion else { return }
        let old = restingEmotion
        restingEmotion = emotion
        if isActive, isIdleBlinking, !isTransitioning, displayedEmotion == old {
            presentEmotion(.idle)
        }
    }

    init(
        onEmotionRequested: @escaping @MainActor (OSOEmotion) -> Void = { _ in }
    ) {
        blinkSpec = .standard
        tensionSpec = .angry
        self.onEmotionRequested = onEmotionRequested
    }

    init(
        blinkSpec: OSOBlinkMotionSpec,
        tensionSpec: OSOTensionMotionSpec,
        onEmotionRequested: @escaping @MainActor (OSOEmotion) -> Void = { _ in }
    ) {
        self.blinkSpec = blinkSpec
        self.tensionSpec = tensionSpec
        self.onEmotionRequested = onEmotionRequested
    }

    func start(reducesMotion: Bool = false) {
        self.reducesMotion = reducesMotion
        guard !isActive else { return }
        isActive = true
        if displayedEmotion == restingEmotion { beginIdleBlinkLoop() }
        else { presentEmotion(.idle) }
    }

    func setReducesMotion(_ reducesMotion: Bool) {
        self.reducesMotion = reducesMotion
    }

    func setSpeechActive(_ active: Bool) {
        guard speechIsActive != active else { return }
        speechIsActive = active
        idleBlinkScheduler.observeSpeech(active, at: ProcessInfo.processInfo.systemUptime)
        updateAttention()
        if active {
            // A blink already closing must finish, rather than become a tiny
            // aborted blink followed by another source's full blink.
            if !socialCueIsRunning || isAcknowledging { cancelSocialCue() }
            interruptPendingExpression()
        } else if isActive {
            requestSocialBlink(depth: 0.24, delay: 0.12)
        }
    }

    /// Cancel only the unpublished decision; retain the currently visible pose.
    private func interruptPendingExpression() {
        guard pendingExpression != nil,
              ProcessInfo.processInfo.systemUptime >= attentionProtectedUntil else { return }
        pendingExpression = nil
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
                        deadline: start.advanced(by: .seconds(OSOBlinkSwapMotionSpec.emotionToIdle.totalDuration)),
                        token: token)
                    self.resetTransientState()
                    self.beginIdleBlinkLoop(reusing: token)
                } catch { }
            }
        }
    }

    func setAwaitingReaction(_ awaiting: Bool) {
        awaitingReaction = awaiting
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
        guard !speechIsActive else { return }
        attentionReleaseTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(self?.awaitingReaction == true ? 3.2 : 1.0)) }
            catch { return }
            guard let self, self.isActive, !self.speechIsActive else { return }
            withAnimation(.easeInOut(duration: self.reducesMotion ? 0 : 0.35)) { self.attentionWeight = 0 }
        }
    }

    func presentImmediateEmotion(_ emotion: OSOEmotion, fromHardware: Bool = false) {
        guard ProcessInfo.processInfo.systemUptime >= careProtectedUntil else { return }
        attentionProtectedUntil = ProcessInfo.processInfo.systemUptime + 2
        immediateAttentionTask?.cancel()
        withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.12)) { attentionWeight = 0 }
        presentEmotion(emotion, fromHardware: fromHardware)
        immediateAttentionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard let self, self.isActive else { return }
            if self.speechIsActive { self.updateAttention() }
        }
    }

    func acknowledgeEmotion(_ emotion: OSOEmotion) {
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
        isAcknowledging = false
        if preservingBlink { blinkProgress = max(blinkProgress, inherited) }
    }

    private func requestSocialBlink(depth: CGFloat, delay: TimeInterval = 0) {
        let now = ProcessInfo.processInfo.systemUptime
        guard isActive, !socialCueIsRunning, gazeLockWeight < 0.5,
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

    func updateGazePhase(_ phase: OSOGazeMotion.Phase) {
        gazePhase = phase
        guard isIdleBlinking else { return }
        idleBlinkScheduler.observe(
            phase,
            at: ProcessInfo.processInfo.systemUptime,
            blinkAfterSettling: Double.random(in: 0 ... 1) < 0.15,
            settlingDelay: Double.random(in: 0.18 ... 0.35)
        )
    }

    func stop() {
        careProtectedUntil = 0
        isActive = false
        pendingExpression = nil
        attentionReleaseTask?.cancel()
        cancelSocialCue()
        immediateAttentionTask?.cancel()
        speechIsActive = false
        awaitingReaction = false
        attentionProtectedUntil = 0
        attentionWeight = 0
        socialBlinkProgress = 0
        isAcknowledging = false
        lastBlinkAt = -.infinity
        lastAcknowledgementAt = -.infinity
        sourcePose = OSOEyePose(emotion: .idle)
        invalidateCurrentSequence()
        resetTransientState()
        publishDisplayedEmotion(.idle)
        transitionProgress = 0
        idleBlinkScheduler = OSOIdleBlinkScheduler()
        gazePhase = .searching
    }

    func presentEmotion(_ emotion: OSOEmotion, fromHardware: Bool = false) {
        guard ProcessInfo.processInfo.systemUptime >= careProtectedUntil else { return }
        if !isActive {
            isActive = true
        }

        suppressesHardwareOutput = fromHardware
        usesEatingSound = fromHardware && emotion == .happy
        let currentPose = sampledPose()
        invalidateCurrentSequence()
        sourcePose = currentPose
        transitionProgress = 0
        cancelSocialCue(preservingBlink: true)
        pendingExpression = emotion
        let startedAt = clock.now
        handleEmotionEvent(emotion, source: .explicitRequest)
        // Preserve the current expression and eyelid position until closed,
        // including when a new request interrupts an in-flight blink.

        let token = generation
        let spec = OSOEyeMotionSpec.spec(for: emotion)
        let deadline = startedAt.advanced(by: .seconds(spec.totalDuration))
        presentationTask = Task { [weak self] in
            await self?.runEmotionSequence(
                emotion: emotion,
                spec: spec,
                token: token,
                deadline: deadline
            )
        }
    }

    private func runEmotionSequence(
        emotion: OSOEmotion,
        spec: OSOEyeMotionSpec,
        token: UInt64,
        deadline: ContinuousClock.Instant
    ) async {
        do {
            try ensureCurrent(token)
            if emotion == .questioned {
                withAnimation(.easeOut(duration: reducesMotion ? 0 : 0.16)) { gazeLockWeight = 1 }
            }
            if emotion == .idle {
                try await performExplicitIdleTransition(deadline: deadline, token: token)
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
                    deadline: exitStart.advanced(by: .seconds(OSOBlinkSwapMotionSpec.emotionToIdle.totalDuration)),
                    token: token
                )
                resetTransientState()
                beginIdleBlinkLoop(reusing: token)
                return
            }

            if spec.includesTensionJitter, !reducesMotion {
                try await performTensionJitter(token: token)
            }

            let exitSwapSpec = OSOBlinkSwapMotionSpec.emotionToIdle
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
        deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        let spec = OSOBlinkSwapMotionSpec.explicitIdle
        let startedAt = deadline.advanced(by: .seconds(-spec.totalDuration))
        try await performTimedIdleBlinkSwap(
            sourceEmotion: .idle,
            eventSource: .explicitRequest,
            spec: spec,
            startedAt: startedAt,
            deadline: deadline,
            token: token
        )
    }

    private func performExitTransition(
        emotion: OSOEmotion,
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
        if restingEmotion == .idle { soundCueID &+= 1 }
        else if !suppressesHardwareOutput { onEmotionRequested(restingEmotion) }
        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: remainingDuration(until: deadline, maximum: 0.42), curve: .easeOut)
        try await sleep(until: deadline, token: token)
        blinkProgress = 0
        isTransitioning = false
        recordCompletedBlink()
    }

    /// Expression geometry changes in one frame, exclusively behind closed lids.
    private func publishClosedPose(_ emotion: OSOEmotion) {
        pendingExpression = nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sourcePose = OSOEyePose(emotion: emotion)
            publishDisplayedEmotion(emotion)
            transitionProgress = 1
            tensionOffsetX = 0
        }
    }

    private func performTimedIdleBlinkSwap(
        sourceEmotion: OSOEmotion,
        eventSource: OSOEmotionEventSource,
        spec: OSOBlinkSwapMotionSpec,
        startedAt: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant,
        token: UInt64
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
        publishClosedPose(restingEmotion)
        if restingEmotion == .idle { soundCueID &+= 1 }
        else if !suppressesHardwareOutput { onEmotionRequested(restingEmotion) }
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
        emotion: OSOEmotion,
        spec: OSOEyeMotionSpec,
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
            soundCueID &+= 1
            recordCompletedBlink()
        case let .blinkSwap(configuredSpec):
            try await performBlinkSwap(spec: configuredSpec, token: token) {
                self.publishClosedPose(emotion)
                self.soundCueID &+= 1
            }
        }
        isTransitioning = false
    }

    private func sampledPose() -> OSOEyePose { sourcePose }

    private func performBlinkSwap(
        spec: OSOBlinkSwapMotionSpec,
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
                    ), !self.socialCueIsRunning {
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
        ordinaryBlinkIsRunning = true
        defer { if generation == token { ordinaryBlinkIsRunning = false } }

        blinkPresentationPhase = .generalClosing
        animateBlink(to: 1, duration: blinkSpec.closeDuration, curve: .easeIn)
        try await sleep(blinkSpec.closeDuration, token: token)
        try await sleep(blinkSpec.closedHoldDuration, token: token)

        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: blinkSpec.openDuration, curve: .easeOut)
        try await sleep(blinkSpec.openDuration, token: token)
        recordCompletedBlink()
    }

    private func recordCompletedBlink() {
        lastBlinkAt = ProcessInfo.processInfo.systemUptime
        idleBlinkScheduler.didBlink(
            at: ProcessInfo.processInfo.systemUptime,
            nextInterval: Double.random(in: blinkSpec.idleInterval)
        )
    }

    private func performOptionalBlink(token: UInt64) async throws {
        try ensureCurrent(token)
        guard !socialCueIsRunning, ProcessInfo.processInfo.systemUptime - lastBlinkAt >= 2 else { return }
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
        curve: OSOEyeMotionCurve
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
        _ curve: OSOEyeMotionCurve,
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
        withAnimation(.easeOut(duration: reducesMotion || !isActive ? 0 : 0.2)) { gazeLockWeight = 0 }
        blinkProgress = 0
        blinkPresentationPhase = .generalClosing
        tensionOffsetX = 0
    }

    private func publishDisplayedEmotion(_ emotion: OSOEmotion) {
        displayedEmotion = emotion
    }

    private func handleEmotionEvent(
        _ emotion: OSOEmotion,
        source: OSOEmotionEventSource
    ) {
        switch source {
        case .explicitRequest:
            if !suppressesHardwareOutput { onEmotionRequested(emotion) }
        case .automaticCompletion:
            break
        }

        logTimeline(event: "emotion_requested", emotion: emotion, source: source)
    }

    private func logTimeline(
        event: String,
        emotion: OSOEmotion,
        source: OSOEmotionEventSource
    ) {
#if DEBUG
        print(
            "[EyeTimeline] event=\(event) emotion=\(emotion.rawValue) " +
                "source=\(source) uptime=\(ProcessInfo.processInfo.systemUptime)"
        )
#endif
    }

    deinit {
        presentationTask?.cancel()
        socialTask?.cancel()
        attentionReleaseTask?.cancel()
        immediateAttentionTask?.cancel()
    }
}
