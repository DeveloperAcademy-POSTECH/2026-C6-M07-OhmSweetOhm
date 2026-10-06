import Combine
import CoreGraphics
import Foundation
import SwiftData

enum PetCamHandTrainingPhase: Equatable {
    case idle
    case offering
    case silhouette
    case explicitGuide
    case tracking
    case success

    var isActive: Bool { self != .idle }
    var detectsHand: Bool {
        switch self {
        case .offering, .silhouette, .explicitGuide, .tracking: true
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
    @Published private(set) var handTrackingPoint: CGPoint?
    @Published private(set) var handTrainingRequestID = 0
    @Published private(set) var handHighFiveRequestID = 0
    @Published private(set) var monthlyHandTrainingCount = 0

    private var greetingTask: Task<Void, Never>?
    private var eatingTask: Task<Void, Never>?
    private var handHintTask: Task<Void, Never>?
    private var handTrainingFinishTask: Task<Void, Never>?
    private var handHintLevel = 0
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
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            self?.isSheepWalking = false

            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.isSheepCloseUp = false

            guard isOnboardingCall else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            if self?.onboardingStep == .sheepGreeting {
                self?.onboardingStep = .snackDrag
            }
        }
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
        if handTrainingPhase.isActive {
            cancelHandTraining()
        }
        isHandTrainingIntroPresented = false
        isTrainingMenuPresented.toggle()
    }

    func dismissTrainingMenu() {
        isTrainingMenuPresented = false
    }

    func presentHandTrainingIntro() {
        refreshMonthlyHandTrainingCount()
        isTrainingMenuPresented = false
        isHandTrainingIntroPresented = true
    }

    func dismissHandTrainingIntro() {
        isHandTrainingIntroPresented = false
    }

    func beginHandTrainingTutorial() {
        isHandTrainingIntroPresented = false
        startHandTraining()
    }

    func startHandTraining() {
        handHintTask?.cancel()
        handTrainingFinishTask?.cancel()
        isTrainingMenuPresented = false
        isHandTrainingIntroPresented = false
        handHintLevel = 0
        handTrackingPoint = nil
        handTrainingPhase = .offering
        handTrainingRequestID &+= 1

        handHintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self,
                  handTrainingPhase.isActive,
                  handTrainingPhase != .success else { return }
            handHintLevel = 1
            if handTrainingPhase != .tracking {
                handTrainingPhase = .silhouette
            }

            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled,
                  handTrainingPhase.isActive,
                  handTrainingPhase != .success else { return }
            handHintLevel = 2
            if handTrainingPhase != .tracking {
                handTrainingPhase = .explicitGuide
            }
        }
    }

    func handPresenceChanged(isPresent: Bool, at point: CGPoint?) {
        guard handTrainingPhase.detectsHand || handTrainingPhase == .tracking else {
            return
        }

        handTrackingPoint = isPresent ? point : nil
        if isPresent {
            handTrainingPhase = .tracking
        } else {
            switch handHintLevel {
            case 0: handTrainingPhase = .offering
            case 1: handTrainingPhase = .silhouette
            default: handTrainingPhase = .explicitGuide
            }
        }
    }

    func completeHandTraining() {
        guard handTrainingPhase.isActive,
              handTrainingPhase != .success else { return }
        handHintTask?.cancel()
        handTrackingPoint = nil
        handTrainingPhase = .success
        handHighFiveRequestID &+= 1
        recordHandTrainingCompletion()

        handTrainingFinishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.handTrainingPhase = .idle
        }
    }

    func cancelHandTraining() {
        handHintTask?.cancel()
        handTrainingFinishTask?.cancel()
        handTrackingPoint = nil
        handTrainingPhase = .idle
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
