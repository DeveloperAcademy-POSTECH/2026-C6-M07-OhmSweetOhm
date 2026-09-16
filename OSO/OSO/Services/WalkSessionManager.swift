import ActivityKit
import Combine
import Foundation

enum WalkSessionState: Equatable {
    case idle
    case walking
    case completed
}

@MainActor
final class WalkSessionManager: ObservableObject {
    @Published private(set) var state: WalkSessionState = .idle
    @Published private(set) var startDate: Date?
    @Published private(set) var completedDuration: TimeInterval = 0
    @Published private(set) var earnedIntimacy: Int = 0
    private var liveActivity: Activity<WalkActivityAttributes>?
    private let trainingManager: TrainingManager

    init(trainingManager: TrainingManager) {
        self.trainingManager = trainingManager
    }

    func startWalk(at date: Date = .now) {
        guard state != .walking else { return }
        startDate = date
        completedDuration = 0
        earnedIntimacy = 0
        state = .walking
        trainingManager.beginWalk()
        startLiveActivity(at: date)
    }

    @discardableResult
    func endWalk(at date: Date = .now) -> TimeInterval {
        guard state == .walking, let startDate else { return completedDuration }
        let duration = max(0, date.timeIntervalSince(startDate))
        completedDuration = duration
        let completion = trainingManager.completeWalk(duration: duration, at: date)
        earnedIntimacy = completion.intimacyReward
        state = .completed
        endLiveActivity()
        return duration
    }

    func reset() {
        guard state != .walking else { return }
        startDate = nil
        completedDuration = 0
        earnedIntimacy = 0
        state = .idle
    }

    private func startLiveActivity(at date: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = WalkActivityAttributes(petName: "오소", startDate: date)
        let content = ActivityContent(
            state: WalkActivityAttributes.ContentState(isWalking: true),
            staleDate: nil
        )

        do {
            liveActivity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            liveActivity = nil
        }
    }

    private func endLiveActivity() {
        guard let liveActivity else { return }
        self.liveActivity = nil

        let finalContent = ActivityContent(
            state: WalkActivityAttributes.ContentState(isWalking: false),
            staleDate: nil
        )

        Task {
            await liveActivity.end(finalContent, dismissalPolicy: .immediate)
        }
    }
}
