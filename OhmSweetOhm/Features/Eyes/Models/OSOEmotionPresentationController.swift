import Combine
import CoreGraphics
import SwiftUI

@MainActor
final class OSOEmotionPresentationController: ObservableObject {
    @Published private(set) var displayedEmotion: OSOEmotion = .idle
    @Published private(set) var transitionProgress: CGFloat = 0
    @Published private(set) var blinkProgress: CGFloat = 0
    @Published private(set) var blinkPresentationPhase: OSOBlinkPresentationPhase = .generalClosing
    @Published private(set) var tensionOffsetX: CGFloat = 0

    private let blinkSpec: OSOBlinkMotionSpec
    private let tensionSpec: OSOTensionMotionSpec
    private let onDisplayedEmotionChanged: @MainActor (OSOEmotion) -> Void
    private var presentationTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var isActive = false
    private var reducesMotion = false

    init(
        onDisplayedEmotionChanged: @escaping @MainActor (OSOEmotion) -> Void = { _ in }
    ) {
        blinkSpec = .standard
        tensionSpec = .angry
        self.onDisplayedEmotionChanged = onDisplayedEmotionChanged
    }

    init(
        blinkSpec: OSOBlinkMotionSpec,
        tensionSpec: OSOTensionMotionSpec,
        onDisplayedEmotionChanged: @escaping @MainActor (OSOEmotion) -> Void = { _ in }
    ) {
        self.blinkSpec = blinkSpec
        self.tensionSpec = tensionSpec
        self.onDisplayedEmotionChanged = onDisplayedEmotionChanged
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

    func stop() {
        isActive = false
        invalidateCurrentSequence()
        resetTransientState()
        publishDisplayedEmotion(.idle)
        transitionProgress = 0
    }

    func presentEmotion(_ emotion: OSOEmotion) {
        if !isActive {
            isActive = true
        }

        invalidateCurrentSequence()
        resetTransientState()

        guard emotion != .idle else {
            publishDisplayedEmotion(.idle)
            transitionProgress = 0
            beginIdleBlinkLoop()
            return
        }

        publishDisplayedEmotion(emotion)
        transitionProgress = 0

        let token = generation
        let spec = OSOEyeMotionSpec.spec(for: emotion)
        presentationTask = Task { [weak self] in
            await self?.runEmotionSequence(
                spec: spec,
                token: token
            )
        }
    }

    private func runEmotionSequence(
        spec: OSOEyeMotionSpec,
        token: UInt64
    ) async {
        do {
            try await performEnterTransition(spec: spec, token: token)

            if spec.includesTensionJitter, !reducesMotion {
                try await performTensionJitter(token: token)
            }

            try await sleep(spec.fullyPresentedDuration, token: token)

            let blinkCount = Int.random(in: spec.emotionBlinkCount)
            for index in 0 ..< blinkCount {
                try await performBlink(token: token)
                if index < blinkCount - 1 {
                    try await sleep(
                        Double.random(in: blinkSpec.emotionBlinkInterval),
                        token: token
                    )
                }
            }

            try await sleep(spec.finalHoldDuration, token: token)

            tensionOffsetX = 0
            try await performExitBlinkSwap(token: token)

            resetTransientState()
            beginIdleBlinkLoop(reusing: token)
        } catch {
            // Cancellation is the expected interruption path. A stale sequence
            // must never publish Idle after a newer emotion has begun.
        }
    }

    private func performExitBlinkSwap(token: UInt64) async throws {
        try await performBlinkSwap(spec: .emotionToIdle, token: token) {
            self.publishDisplayedEmotion(.idle)
            self.transitionProgress = 0
            self.tensionOffsetX = 0
        }
    }

    private func performEnterTransition(
        spec: OSOEyeMotionSpec,
        token: UInt64
    ) async throws {
        switch spec.enterTransitionStyle {
        case .morph:
            animateTransition(
                to: 1,
                duration: spec.enterDuration,
                curve: spec.enterCurve
            )
            try await sleep(spec.enterDuration, token: token)

        case let .blinkSwap(blinkSwapSpec):
            try await performBlinkSwap(spec: blinkSwapSpec, token: token) {
                self.transitionProgress = 1
            }
        }
    }

    private func performBlinkSwap(
        spec: OSOBlinkSwapMotionSpec,
        token: UInt64,
        swapConfiguration: () -> Void
    ) async throws {
        // A single shared blinkProgress keeps both eyes fully synchronized. The
        // geometry and BLE-visible emotion switch only while both eyes are closed.
        blinkPresentationPhase = .transition
        animateBlink(to: 1, duration: spec.closeDuration, curve: .easeIn)
        try await sleep(spec.closeDuration, token: token)
        try await sleep(spec.closedHoldDuration, token: token)

        try ensureCurrent(token)
        blinkProgress = 1
        swapConfiguration()

        animateBlink(to: 0, duration: spec.openDuration, curve: .easeOut)
        try await sleep(spec.openDuration, token: token)
    }

    private func beginIdleBlinkLoop(reusing token: UInt64? = nil) {
        guard isActive, displayedEmotion == .idle else { return }
        let activeToken = token ?? generation

        presentationTask = Task { [weak self] in
            guard let self else { return }
            do {
                while self.isCurrent(activeToken), self.displayedEmotion == .idle {
                    try await self.sleep(
                        Double.random(in: self.blinkSpec.idleInterval),
                        token: activeToken
                    )
                    try await self.performBlink(token: activeToken)
                }
            } catch {
                // A new emotion or an explicit stop cancels the Idle loop.
            }
        }
    }

    private func performBlink(token: UInt64) async throws {
        try ensureCurrent(token)

        blinkPresentationPhase = .generalClosing
        animateBlink(to: 1, duration: blinkSpec.closeDuration, curve: .linear)
        try await sleep(blinkSpec.closeDuration, token: token)
        try await sleep(blinkSpec.closedHoldDuration, token: token)

        blinkPresentationPhase = .generalOpening
        animateBlink(to: 0, duration: blinkSpec.openDuration, curve: .linear)
        try await sleep(blinkSpec.openDuration, token: token)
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

    private func animateTransition(
        to progress: CGFloat,
        duration: TimeInterval,
        curve: OSOEyeMotionCurve
    ) {
        if reducesMotion {
            transitionProgress = progress
        } else {
            withAnimation(animation(curve, duration: duration)) {
                transitionProgress = progress
            }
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

    private func ensureCurrent(_ token: UInt64) throws {
        try Task.checkCancellation()
        guard isCurrent(token) else { throw CancellationError() }
    }

    private func isCurrent(_ token: UInt64) -> Bool {
        isActive && generation == token && !Task.isCancelled
    }

    private func invalidateCurrentSequence() {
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
        onDisplayedEmotionChanged(emotion)
    }

    deinit {
        presentationTask?.cancel()
    }
}
