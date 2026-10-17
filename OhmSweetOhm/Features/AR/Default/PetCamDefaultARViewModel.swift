import Combine
import CoreGraphics
import Foundation
import SwiftData

@MainActor
final class PetCamDefaultARViewModel: ObservableObject {
    @Published var selectedSnack = PetCamSnack.carrot
    @Published private(set) var isARSpaceReady = false
    @Published private(set) var onboardingStep = PetCamOnboardingStep.microphoneExplanation
    @Published private(set) var isGuidebookPresented = false
    @Published private(set) var isWalkConfirmationPresented = false
    @Published private(set) var isSheepVisible = true
    @Published private(set) var isSheepCloseUp = false
    @Published private(set) var isSheepWalking = false
    @Published private(set) var isSheepEating = false
    @Published private(set) var sheepCallRequestID = 0
    @Published private(set) var isTrainingMenuPresented = false
    @Published private(set) var handCommandTrainingStage = PetCamHandCommandTrainingStage.idle
    @Published private(set) var handTrainingSnackPoint: CGPoint?
    @Published private(set) var handCommandRequestID = 0
    @Published private(set) var trainingClapEventID = 0
    @Published private(set) var handTrainingPhase = PetCamHandTrainingPhase.idle
    @Published private(set) var handTrainingHintLevel = 0
    @Published private(set) var handTrainingRound = 0
    @Published private(set) var handTrackingPoint: CGPoint?
    @Published private(set) var handTrainingRequestID = 0
    @Published private(set) var handTrainingApproachRequestID = 0
    @Published private(set) var handHighFiveRequestID = 0
    @Published private(set) var monthlyHandTrainingCount = 0
    @Published private(set) var handTrainingSkill = min(
        UserDefaults.standard.integer(forKey: "handTrainingSkill"),
        5
    )
    @Published private(set) var hasLearnedHandGesture = UserDefaults.standard.bool(
        forKey: "hasLearnedHandGesture"
    )
    @Published private(set) var hintBook: OSOHintBookKind?

    private let tutorialDefaults: UserDefaults
    private static let tutorialCompletedKey = "ar.onboarding-completed.v1"

    init(userDefaults: UserDefaults = .standard) {
        tutorialDefaults = userDefaults
        if userDefaults.bool(forKey: Self.tutorialCompletedKey) { onboardingStep = .hidden }
    }

    func replayOnboarding() {
        dismissGuidebook()
        cancelHandTraining()
        cancelHandCommandTraining()
        onboardingStep = .microphoneExplanation
        isSheepVisible = true
        isSheepCloseUp = false
        OSOTestEventStore.shared.record("ar_onboarding_replayed")
    }

    private var greetingTask: Task<Void, Never>?
    private var eatingTask: Task<Void, Never>?
    private var handTrainingFinishTask: Task<Void, Never>?
    private var handTrainingHintTask: Task<Void, Never>?
    private var handTrainingStartTask: Task<Void, Never>?
    private var handCommandTrainingTask: Task<Void, Never>?
    private var hintBookTask: Task<Void, Never>?
    private var mustReleaseHandBeforeNextRound = false
    private var previousContactHandPoint: CGPoint?
    private var isHandTrainingApproaching = false
    @Published private(set) var isWaitingForCallFallRescue = false
    private var modelContext: ModelContext?

    func resetSpaceTracking() { isARSpaceReady = false }

    func arSpaceDidBecomeReady() {
        guard !isARSpaceReady else { return }
        isARSpaceReady = true
    }

    func configureTrainingStorage(_ modelContext: ModelContext) {
        self.modelContext = modelContext
        refreshMonthlyHandTrainingCount()
    }

    func beginMicrophoneGuidePushToTalk() {
        isTrainingMenuPresented = false
        switch onboardingStep {
        case .microphoneExplanation:
            onboardingStep = .microphonePrompt
        case .microphonePrompt:
            isSheepVisible = true
            onboardingStep = .microphoneCalling
        case .microphoneCalling, .sheepGreeting, .snackDrag, .snackSelection, .hidden:
            break
        }
    }

    func microphoneStateDidChange(_ state: PetCamMicrophoneState) {
        if state == .disabled || state == .error {
            greetingTask?.cancel()
            isSheepCloseUp = false
            isSheepWalking = false
            onboardingStep = .hidden
        }
    }

    func yampacaWasCalled() {
        OSOTestEventStore.shared.record("interaction_call")
        isTrainingMenuPresented = false
        greetingTask?.cancel()
        let isOnboardingCall = onboardingStep == .microphoneCalling
        if isOnboardingCall {
            onboardingStep = .sheepGreeting
        }
        isSheepWalking = true
        isSheepCloseUp = true
        sheepCallRequestID &+= 1

        greetingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(isOnboardingCall ? 1.0 : 5.6))
            guard !Task.isCancelled else { return }
            self?.isSheepWalking = false

            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            while self?.isWaitingForCallFallRescue == true {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
            }
            self?.isSheepCloseUp = false

            guard isOnboardingCall else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            if self?.onboardingStep == .sheepGreeting {
                self?.onboardingStep = .snackDrag
            }
        }
    }

    func callFallStateChanged(_ isWaitingForRescue: Bool) {
        if isWaitingForCallFallRescue && !isWaitingForRescue {
            isSheepWalking = false
        }
        isWaitingForCallFallRescue = isWaitingForRescue
    }

    func finishSnackDragGuide() {
        snackWasDropped()
    }

    func snackWasDropped() {
        isTrainingMenuPresented = false
        eatingTask?.cancel()
        isSheepEating = true

        eatingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.isSheepEating = false
            if self != nil { OSOTestEventStore.shared.record("interaction_feed") }

            if self?.onboardingStep == .snackDrag {
                self?.onboardingStep = .snackSelection
            }
        }
    }

    func finishSnackSelectionGuide(with snack: PetCamSnack) {
        selectedSnack = snack
        tutorialDefaults.set(true, forKey: Self.tutorialCompletedKey)
        OSOTestEventStore.shared.record("ar_onboarding_completed")
        onboardingStep = .hidden
    }

    func presentGuidebook() {
        isTrainingMenuPresented = false
        hideHintBook()
        isGuidebookPresented = true
    }

    func dismissGuidebook() {
        isGuidebookPresented = false
    }

    func presentWalkConfirmation() {
        isTrainingMenuPresented = false
        guard !isWalkConfirmationPresented else { return }
        hideHintBook()
        isWalkConfirmationPresented = true
    }

    func dismissWalkConfirmation() {
        isWalkConfirmationPresented = false
    }

    func toggleTrainingMenu() {
        guard !isHandTrainingApproaching else { return }
        hideHintBook()
        if handCommandTrainingStage != .idle {
            cancelHandCommandTraining()
        }
        if handTrainingPhase.isActive {
            cancelHandTraining()
        }
        isTrainingMenuPresented.toggle()
    }

    func dismissTrainingMenu() {
        isTrainingMenuPresented = false
    }

    func startHandCommandTraining() {
        OSOTestEventStore.shared.record("training_opened", outcome: "voice_command")
        refreshMonthlyHandTrainingCount()
        if handTrainingPhase.isActive {
            cancelHandTraining()
        }
        handCommandTrainingTask?.cancel()
        isTrainingMenuPresented = false
        handTrainingSnackPoint = nil
        hideHintBook()
        handCommandTrainingStage = .intro
    }

    func beginHandCommandTutorial() {
        guard handCommandTrainingStage == .intro else { return }
        handCommandTrainingStage = .waitingForSnack
        scheduleHintBook(.teachPaw, after: 0.8, duration: 4)
    }

    func updateHandTrainingSnackDrag(at point: CGPoint) {
        guard handCommandTrainingStage == .waitingForSnack
                || handCommandTrainingStage == .waitingForCommand else { return }
        if handCommandTrainingStage == .waitingForSnack {
            OSOTestEventStore.shared.record("training_started", outcome: "voice_command")
        }
        handTrainingSnackPoint = point
        handCommandTrainingStage = .waitingForCommand
        presentHintBook(.askForPaw, duration: 4)
    }

    func endHandTrainingSnackDrag() {
        guard handCommandTrainingStage == .waitingForCommand else { return }
        handCommandTrainingTask?.cancel()
        handCommandTrainingTask = Task { @MainActor [weak self] in
            // 음성 인식의 마지막 결과가 손을 놓은 직후 도착할 수 있다.
            try? await Task.sleep(for: .milliseconds(1_400))
            guard !Task.isCancelled,
                  let self,
                  handCommandTrainingStage == .waitingForCommand else { return }
            OSOTestEventStore.shared.record("training_interrupted", outcome: "snack_released")
            handTrainingSnackPoint = nil
            handCommandTrainingStage = .waitingForSnack
            handCommandTrainingTask = nil
        }
    }

    func handCommandWasHeard() {
        guard handCommandTrainingStage == .waitingForCommand,
              handTrainingSnackPoint != nil else { return }
        handCommandTrainingStage = .pawOffered
        handCommandRequestID &+= 1
        presentHintBook(.rewardSuccess, duration: 2)

        handCommandTrainingTask?.cancel()
        handCommandTrainingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled,
                  let self,
                  handCommandTrainingStage == .pawOffered else { return }
            handCommandTrainingStage = .rewarded
            handTrainingSnackPoint = nil
            isSheepEating = true
            hasLearnedHandGesture = true
            UserDefaults.standard.set(true, forKey: "hasLearnedHandGesture")
            recordHandTrainingCompletion()
            handTrainingSkill = min(handTrainingSkill + 1, 5)
            UserDefaults.standard.set(handTrainingSkill, forKey: "handTrainingSkill")
            presentHintBook(.pawTrainingCompleted, duration: 2.5)

            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            isSheepEating = false
            trainingClapEventID &+= 1
            try? await Task.sleep(for: .seconds(1.35))
            guard !Task.isCancelled else { return }
            handCommandTrainingStage = .waitingForSnack
            handCommandTrainingTask = nil
        }
    }

    func cancelHandCommandTraining() {
        if handCommandTrainingStage == .waitingForCommand || handCommandTrainingStage == .pawOffered {
            OSOTestEventStore.shared.record("training_interrupted", outcome: "voice_command")
        }
        handCommandTrainingTask?.cancel()
        handCommandTrainingTask = nil
        handTrainingSnackPoint = nil
        handCommandTrainingStage = .idle
        isSheepEating = false
        hideHintBook()
    }

    func presentUnavailableTrainingHint() {
        presentHintBook(.trainingUnavailable, duration: 2.5)
    }

    func presentHintBook(
        _ kind: OSOHintBookKind,
        duration: TimeInterval = 3
    ) {
        hintBookTask?.cancel()
        hintBook = kind
        hintBookTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.hintBook = nil
            self?.hintBookTask = nil
        }
    }

    func scheduleHintBook(
        _ kind: OSOHintBookKind,
        after delay: TimeInterval,
        duration: TimeInterval = 3
    ) {
        hintBookTask?.cancel()
        hintBook = nil
        hintBookTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            presentHintBook(kind, duration: duration)
        }
    }

    func hideHintBook() {
        hintBookTask?.cancel()
        hintBookTask = nil
        hintBook = nil
    }

    func beginHandTrainingApproach() {
        refreshMonthlyHandTrainingCount()
        isTrainingMenuPresented = false
        isHandTrainingApproaching = true
        isSheepCloseUp = true
        isSheepWalking = true
        handTrainingApproachRequestID &+= 1
    }

    func handTrainingApproachDidComplete() {
        guard isHandTrainingApproaching else { return }
        isHandTrainingApproaching = false
        isSheepWalking = false
        startHandTraining()
    }

    func startHandTraining() {
        OSOTestEventStore.shared.record("training_started", outcome: "hand_tracking")
        handTrainingStartTask?.cancel()
        handTrainingFinishTask?.cancel()
        handTrainingHintTask?.cancel()
        isTrainingMenuPresented = false
        handTrackingPoint = nil
        handTrainingHintLevel = 0
        handTrainingRound = 0
        mustReleaseHandBeforeNextRound = false
        previousContactHandPoint = nil
        handTrainingPhase = .observing
        handTrainingStartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.beginHandOffer()
        }
    }

    private func beginHandOffer() {
        handTrainingPhase = .offering
        handTrainingHintLevel = 0
        handTrainingRequestID &+= 1
        scheduleHandHints()
    }

    private func scheduleHandHints() {
        handTrainingHintTask?.cancel()
        guard handTrainingPhase == .offering,
              handTrainingRound == 0 else { return }
        handTrainingHintTask = Task { @MainActor [weak self] in
            for level in 1...3 {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled,
                      self?.handTrainingPhase == .offering else { return }
                self?.handTrainingHintLevel = level
            }
        }
    }

    func handPresenceChanged(isPresent: Bool, at point: CGPoint?) {
        guard handTrainingPhase.detectsHand else {
            return
        }

        if mustReleaseHandBeforeNextRound {
            if !isPresent || point.map({ point in
                guard let previousContactHandPoint else { return false }
                return hypot(
                    point.x - previousContactHandPoint.x,
                    point.y - previousContactHandPoint.y
                ) > 0.12
            }) == true {
                mustReleaseHandBeforeNextRound = false
            } else {
                return
            }
        }

        handTrackingPoint = isPresent ? point : nil
        if isPresent {
            handTrainingHintTask?.cancel()
            handTrainingHintLevel = 0
        }
        if handTrainingPhase == .pawOffered && isPresent {
            return
        }
        if isPresent {
            handTrainingPhase = .tracking
        } else {
            handTrainingPhase = .offering
            if handTrainingHintTask == nil || handTrainingHintTask?.isCancelled == true {
                handTrainingHintLevel = 0
                scheduleHandHints()
            }
        }
    }

    func completeHandTraining() {
        guard handTrainingPhase == .tracking,
              handTrackingPoint != nil else { return }
        handTrainingHintTask?.cancel()
        previousContactHandPoint = handTrackingPoint
        handTrainingPhase = .success
        handHighFiveRequestID &+= 1

        handTrainingFinishTask?.cancel()
        handTrainingFinishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, let self else { return }
            handTrackingPoint = nil
            if handTrainingRound < 2 {
                handTrainingRound += 1
                mustReleaseHandBeforeNextRound = true
                handTrainingPhase = .observing
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                beginHandOffer()
            } else {
                completeHandPromise()
            }
        }
    }

    func handPawWasRetracted() {
        guard handTrainingPhase == .pawOffered else { return }
        handTrainingPhase = handTrackingPoint == nil ? .offering : .tracking
    }

    private func completeHandPromise() {
        handTrainingPhase = .mastered
        hasLearnedHandGesture = true
        UserDefaults.standard.set(true, forKey: "hasLearnedHandGesture")
        recordHandTrainingCompletion()
        handTrainingSkill = min(handTrainingSkill + 1, 5)
        UserDefaults.standard.set(handTrainingSkill, forKey: "handTrainingSkill")
        handTrainingFinishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.handTrainingPhase = .idle
            self?.isSheepCloseUp = false
        }
    }

    func cancelHandTraining() {
        if handTrainingPhase.isActive && handTrainingPhase != .mastered {
            OSOTestEventStore.shared.record("training_interrupted", outcome: "hand_tracking")
        }
        handTrainingStartTask?.cancel()
        handTrainingFinishTask?.cancel()
        handTrainingHintTask?.cancel()
        handTrackingPoint = nil
        handTrainingHintLevel = 0
        handTrainingRound = 0
        handTrainingPhase = .idle
        isSheepCloseUp = false
    }

    private func recordHandTrainingCompletion() {
        OSOTestEventStore.shared.record("training_completed")
        guard let modelContext else { return }

        modelContext.insert(
            OSOTrainingRecord(trainingType: .extendHand)
        )
        do {
            try modelContext.save()
            refreshMonthlyHandTrainingCount()
        } catch {
            assertionFailure("손 내밀기 훈련 기록 저장 실패: \(error)")
        }
    }

    private func refreshMonthlyHandTrainingCount(now: Date = .now) {
        guard
            let modelContext,
            let month = Calendar.current.dateInterval(of: .month, for: now)
        else { return }

        let type = OSOTrainingType.extendHand.rawValue
        let start = month.start
        let end = month.end
        let descriptor = FetchDescriptor<OSOTrainingRecord>(
            predicate: #Predicate { record in
                record.trainingType == type
                    && record.completedAt >= start
                    && record.completedAt < end
            }
        )

        do {
            monthlyHandTrainingCount = try modelContext.fetchCount(descriptor)
        } catch {
            assertionFailure("이번 달 훈련 기록 조회 실패: \(error)")
        }
    }
}
