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
    @Published private(set) var soundCueID: UInt64 = 0
    @Published private(set) var transitionProgress: CGFloat = 0
    @Published private(set) var blinkProgress: CGFloat = 0
    @Published private(set) var blinkPresentationPhase: OSOBlinkPresentationPhase = .generalClosing
    @Published private(set) var tensionOffsetX: CGFloat = 0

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
        beginIdleBlinkLoop()
    }

    func setReducesMotion(_ reducesMotion: Bool) {
        self.reducesMotion = reducesMotion
    }

    func updateGazePhase(_ phase: OSOGazeMotion.Phase) {
        gazePhase = phase
        guard isIdleBlinking else { return }
        idleBlinkScheduler.observe(
            phase,
            at: ProcessInfo.processInfo.systemUptime,
            blinkAfterSettling: Double.random(in: 0 ... 1) < 0.35,
            settlingDelay: Double.random(in: 0.18 ... 0.35)
        )
    }

    func stop() {
        isActive = false
        invalidateCurrentSequence()
        resetTransientState()
        publishDisplayedEmotion(.idle)
        transitionProgress = 0
        idleBlinkScheduler = OSOIdleBlinkScheduler()
        gazePhase = .searching
    }

    func presentEmotion(_ emotion: OSOEmotion) {
        if !isActive {
            isActive = true
        }

        invalidateCurrentSequence()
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
            if emotion == .idle {
                try await performExplicitIdleTransition(deadline: deadline, token: token)
                resetTransientState()
                beginIdleBlinkLoop(reusing: token)
                return
            }

            try await performEnterTransition(emotion: emotion, spec: spec, token: token)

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
            try await performExitBlinkSwap(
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

    private func performExitBlinkSwap(
        emotion: OSOEmotion,
        startedAt: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant,
        token: UInt64
    ) async throws {
        try await performTimedIdleBlinkSwap(
            sourceEmotion: emotion,
            eventSource: .automaticCompletion,
            spec: .emotionToIdle,
            startedAt: startedAt,
            deadline: deadline,
            token: token
        )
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
        logTimeline(
            event: "exit_transition_started",
            emotion: sourceEmotion,
            source: eventSource
        )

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
        publishDisplayedEmotion(.idle)
        soundCueID &+= 1
        transitionProgress = 0
        tensionOffsetX = 0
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
        let blinkSwapSpec: OSOBlinkSwapMotionSpec
        switch spec.enterTransitionStyle {
        case .morph:
            blinkSwapSpec = .emotionToIdle
        case let .blinkSwap(configuredSpec):
            blinkSwapSpec = configuredSpec
        }
        try await performBlinkSwap(spec: blinkSwapSpec, token: token) {
            self.publishDisplayedEmotion(emotion)
            self.soundCueID &+= 1
            self.transitionProgress = emotion == .idle ? 0 : 1
            self.tensionOffsetX = 0
        }
    }

    private func performBlinkSwap(
        spec: OSOBlinkSwapMotionSpec,
        token: UInt64,
        swapConfiguration: () -> Void
    ) async throws {
        // A single shared blinkProgress keeps both eyes fully synchronized. The
        // geometry and BLE-visible emotion switch only while both eyes are closed.
        blinkPresentationPhase = .generalClosing
        animateBlink(to: 1, duration: spec.closeDuration, curve: .easeIn)
        try await sleep(spec.closeDuration, token: token)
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
        guard isActive, displayedEmotion == .idle else { return }
        let activeToken = token ?? generation

        isIdleBlinking = true
        idleBlinkScheduler.scheduleIfNeeded(
            at: ProcessInfo.processInfo.systemUptime,
            interval: Double.random(in: blinkSpec.idleInterval)
        )
        presentationTask = Task { [weak self] in
            guard let self else { return }
            do {
                while self.isCurrent(activeToken), self.displayedEmotion == .idle {
                    if self.idleBlinkScheduler.shouldBlink(
                        at: ProcessInfo.processInfo.systemUptime, phase: self.gazePhase
                    ) {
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
        idleBlinkScheduler.didBlink(
            at: ProcessInfo.processInfo.systemUptime,
            nextInterval: Double.random(in: blinkSpec.idleInterval)
        )
    }

    private func performOptionalBlink(token: UInt64) async throws {
        try ensureCurrent(token)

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
        isIdleBlinking = false
        generation &+= 1
        presentationTask?.cancel()
        presentationTask = nil
    }

    private func resetTransientState() {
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
            onEmotionRequested(emotion)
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
    }
}
