import ActivityKit
import Foundation

@MainActor
final class PetCareActivityManager: ObservableObject {
    enum Status: Equatable {
        case idle
        case scheduled(Date)
        case active
        case unavailable
        case failed(String)

        var message: String? {
            switch self {
            case .idle:
                nil
            case .scheduled:
                "앱을 나가도 예약한 시각에 양파카가 불러요."
            case .active:
                "양파카가 Dynamic Island에서 기다리고 있어요."
            case .unavailable:
                "이 기기에서는 Live Activity를 사용할 수 없어요."
            case .failed(let message):
                message
            }
        }
    }

    @Published private(set) var status: Status = .idle
    private var stateObservationTask: Task<Void, Never>?

    var supportsScheduling: Bool {
        if #available(iOS 26.0, *) {
            true
        } else {
            false
        }
    }

    var hasActivity: Bool {
        switch status {
        case .scheduled, .active:
            true
        case .idle, .unavailable, .failed:
            false
        }
    }

    init() {
        refreshStatus()
    }

    func schedule(after delay: TimeInterval) async {
        guard #available(iOS 26.0, *) else {
            await startNow()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            status = .unavailable
            return
        }

        await endExistingActivities()

        let startDate = Date.now.addingTimeInterval(delay)
        let activityContent = content(startedAt: startDate)
        let alert = AlertConfiguration(
            title: "양파카가 기다리고 있어요",
            body: "같이 놀자!",
            sound: .default
        )

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: activityContent,
                pushType: nil,
                style: .standard,
                alertConfiguration: alert,
                start: startDate
            )
            status = .scheduled(startDate)
            observe(activity)
        } catch {
            status = .failed("예약하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
    }

    func startNow() async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            status = .unavailable
            return
        }

        await endExistingActivities()

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content(startedAt: .now),
                pushType: nil
            )
            status = .active
            observe(activity)
        } catch {
            status = .failed("불러오지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
    }

    func end() async {
        await endExistingActivities()
        status = .idle
    }

    private func refreshStatus() {
        guard let activity = Activity<PetCareAttributes>.activities.first else {
            status = .idle
            return
        }

        apply(activity.activityState, scheduledAt: activity.content.state.startedAt)
        observe(activity)
    }

    private var attributes: PetCareAttributes {
        PetCareAttributes(petName: "양파카")
    }

    private func content(startedAt: Date) -> ActivityContent<PetCareAttributes.ContentState> {
        ActivityContent(
            state: PetCareAttributes.ContentState(
                message: "같이 놀자!",
                startedAt: startedAt
            ),
            staleDate: startedAt.addingTimeInterval(60 * 60),
            relevanceScore: 100
        )
    }

    private func observe(_ activity: Activity<PetCareAttributes>) {
        stateObservationTask?.cancel()
        stateObservationTask = Task { [weak self] in
            for await activityState in activity.activityStateUpdates {
                guard !Task.isCancelled else { return }
                self?.apply(
                    activityState,
                    scheduledAt: activity.content.state.startedAt
                )
            }
        }
    }

    private func apply(_ activityState: ActivityState, scheduledAt: Date) {
        if #available(iOS 26.0, *), activityState == .pending {
            status = .scheduled(scheduledAt)
            return
        }

        switch activityState {
        case .active, .stale:
            status = .active
        case .ended, .dismissed:
            status = .idle
        default:
            status = .idle
        }
    }

    private func endExistingActivities() async {
        stateObservationTask?.cancel()
        stateObservationTask = nil

        for activity in Activity<PetCareAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
