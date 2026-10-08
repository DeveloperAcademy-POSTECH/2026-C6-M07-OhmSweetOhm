import Combine
import CoreGraphics
import Foundation
import SwiftData

enum PetCamHandTrainingPhase: Equatable {
    case idle
    case offering
    case tracking
    case pawOffered
    case success

    var isActive: Bool { self != .idle }
    var detectsHand: Bool {
        switch self {
        case .offering, .tracking, .pawOffered: true
        case .idle, .success: false
        }
    }
}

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
    @Published private(set) var isHandTrainingIntroPresented = false
    @Published private(set) var handTrainingPhase = PetCamHandTrainingPhase.idle
    @Published private(set) var handTrainingHintLevel = 0
    @Published private(set) var handTrackingPoint: CGPoint?
    @Published private(set) var handTrainingRequestID = 0
    @Published private(set) var handTrainingApproachRequestID = 0
    @Published private(set) var handHighFiveRequestID = 0
    @Published private(set) var monthlyHandTrainingCount = 0
    @Published private(set) var handTrainingSkill = min(
        UserDefaults.standard.integer(forKey: "handTrainingSkill"),
        5
    )

    private var greetingTask: Task<Void, Never>?
    private var eatingTask: Task<Void, Never>?
    private var handTrainingFinishTask: Task<Void, Never>?
    private var handTrainingRewardTask: Task<Void, Never>?
    private var handTrainingHintTask: Task<Void, Never>?
    private var didRecordHandTrainingThisSession = false
    private var isHandTrainingApproaching = false
    private var isWaitingForCallFallRescue = false
    private var modelContext: ModelContext?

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
            try? await Task.sleep(for: .seconds(5.6))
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

            if self?.onboardingStep == .snackDrag {
                self?.onboardingStep = .snackSelection
            }
        }
    }

    func finishSnackSelectionGuide(with snack: PetCamSnack) {
        selectedSnack = snack
        onboardingStep = .hidden
    }

    func presentGuidebook() {
        isTrainingMenuPresented = false
        isGuidebookPresented = true
    }

    func dismissGuidebook() {
        isGuidebookPresented = false
    }

    func presentWalkConfirmation() {
        isTrainingMenuPresented = false
        guard !isWalkConfirmationPresented else { return }
        isWalkConfirmationPresented = true
    }

    func dismissWalkConfirmation() {
        isWalkConfirmationPresented = false
    }

    func toggleTrainingMenu() {
        guard !isHandTrainingApproaching else { return }
        if handTrainingPhase.isActive {
            cancelHandTraining()
        }
        isHandTrainingIntroPresented = false
        isTrainingMenuPresented.toggle()
    }

    func dismissTrainingMenu() {
        isTrainingMenuPresented = false
    }

    func beginHandTrainingApproach() {
        refreshMonthlyHandTrainingCount()
        isTrainingMenuPresented = false
        isHandTrainingIntroPresented = false
        isHandTrainingApproaching = true
        isSheepCloseUp = true
        isSheepWalking = true
        handTrainingApproachRequestID &+= 1
    }

    func handTrainingApproachDidComplete() {
        guard isHandTrainingApproaching else { return }
        isHandTrainingApproaching = false
        isSheepWalking = false
        isHandTrainingIntroPresented = true
    }

    func dismissHandTrainingIntro() {
        isHandTrainingIntroPresented = false
        isSheepCloseUp = false
    }

    func beginHandTrainingTutorial() {
        isHandTrainingIntroPresented = false
        startHandTraining()
    }

    func startHandTraining() {
        handTrainingFinishTask?.cancel()
        handTrainingRewardTask?.cancel()
        handTrainingHintTask?.cancel()
        isTrainingMenuPresented = false
        isHandTrainingIntroPresented = false
        handTrackingPoint = nil
        handTrainingHintLevel = 0
        didRecordHandTrainingThisSession = false
        handTrainingPhase = .offering
        handTrainingRequestID &+= 1

        handTrainingHintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled,
                  self?.handTrainingPhase == .offering else { return }
            self?.handTrainingHintLevel = 1

            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled,
                  self?.handTrainingPhase == .offering else { return }
            self?.handTrainingHintLevel = 2
        }
    }

    func handPresenceChanged(isPresent: Bool, at point: CGPoint?) {
        guard handTrainingPhase.detectsHand else {
            return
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
        }
    }

    func completeHandTraining() {
        guard handTrainingPhase == .tracking,
              handTrackingPoint != nil else { return }
        handTrainingPhase = .pawOffered
        handTrainingRewardTask?.cancel()
        handTrainingRewardTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            _ = self?.rewardHandTraining()
        }
    }

    func handPawWasRetracted() {
        guard handTrainingPhase == .pawOffered else { return }
        handTrainingRewardTask?.cancel()
        handTrainingPhase = handTrackingPoint == nil ? .offering : .tracking
    }

    @discardableResult
    func rewardHandTraining() -> Bool {
        guard handTrainingPhase == .pawOffered,
              handTrackingPoint != nil else { return false }
        handTrainingRewardTask?.cancel()
        handTrainingFinishTask?.cancel()
        handTrainingPhase = .success
        handHighFiveRequestID &+= 1
        if !didRecordHandTrainingThisSession {
            recordHandTrainingCompletion()
            didRecordHandTrainingThisSession = true
        }
        handTrainingSkill = min(handTrainingSkill + 1, 5)
        UserDefaults.standard.set(handTrainingSkill, forKey: "handTrainingSkill")

        handTrainingFinishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            self?.handTrackingPoint = nil
            self?.handTrainingPhase = .offering
        }
        return true
    }

    func cancelHandTraining() {
        handTrainingFinishTask?.cancel()
        handTrainingRewardTask?.cancel()
        handTrainingHintTask?.cancel()
        handTrackingPoint = nil
        handTrainingHintLevel = 0
        handTrainingPhase = .idle
        isSheepCloseUp = false
    }

    private func recordHandTrainingCompletion() {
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
