import ActivityKit
import Foundation

@MainActor
final class OSOWalkLiveActivityManager {
    static let shared = OSOWalkLiveActivityManager()
    private static let itemDiscoveryPresentationSeconds = 15

    private var activity: Activity<OSOWalkActivityAttributes>?
    private var distanceUpdateTask: Task<Void, Never>?
    private var itemDiscoveryDismissTask: Task<Void, Never>?
    private var currentDistanceCentimeters: Int?
    private var isItemDiscoveryPresented = false
    private var latestDiscoveredItemName: String?
    private var latestDiscoveredMaterial: OSOWalkActivityMaterial?
    private var discoveredMaterials: [OSOWalkActivityMaterial] = []

    func start(startedAt: Date) {
        end()

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let initialDistance = Self.randomDistance()
        currentDistanceCentimeters = initialDistance
        let initialState = OSOWalkActivityAttributes.ContentState(
            distanceCentimeters: initialDistance
        )

        do {
            activity = try Activity.request(
                attributes: OSOWalkActivityAttributes(startedAt: startedAt),
                content: ActivityContent(state: initialState, staleDate: nil),
                pushType: nil
            )
            scheduleDistanceUpdates()
        } catch {
            activity = nil
        }
    }

    func end() {
        distanceUpdateTask?.cancel()
        distanceUpdateTask = nil
        itemDiscoveryDismissTask?.cancel()
        itemDiscoveryDismissTask = nil
        currentDistanceCentimeters = nil
        isItemDiscoveryPresented = false
        latestDiscoveredItemName = nil
        latestDiscoveredMaterial = nil
        discoveredMaterials = []

        let activitiesToEnd = Activity<OSOWalkActivityAttributes>.activities
        self.activity = nil

        guard !activitiesToEnd.isEmpty else { return }

        Task {
            for activity in activitiesToEnd {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func replaceItemDiscoveries(with materials: [OSOWalkMaterial]) {
        guard activity != nil else { return }

        itemDiscoveryDismissTask?.cancel()
        discoveredMaterials = materials.compactMap {
            OSOWalkActivityMaterial(rawValue: $0.rawValue)
        }
        latestDiscoveredItemName = materials.last?.displayName
        latestDiscoveredMaterial = discoveredMaterials.last
        isItemDiscoveryPresented = latestDiscoveredMaterial != nil
        updateActivityState(alertsUser: isItemDiscoveryPresented)
        scheduleItemDiscoveryDismissal()
    }

    func showItemDiscovery(material: OSOWalkMaterial) {
        guard activity != nil else { return }

        itemDiscoveryDismissTask?.cancel()
        isItemDiscoveryPresented = true
        latestDiscoveredItemName = material.displayName
        latestDiscoveredMaterial = OSOWalkActivityMaterial(
            rawValue: material.rawValue
        )
        if let latestDiscoveredMaterial {
            discoveredMaterials.append(latestDiscoveredMaterial)
        }
        updateActivityState(alertsUser: true)

        scheduleItemDiscoveryDismissal()
    }

    func dismissItemDiscovery() {
        guard activity != nil, isItemDiscoveryPresented else { return }

        itemDiscoveryDismissTask?.cancel()
        itemDiscoveryDismissTask = nil
        isItemDiscoveryPresented = false
        updateActivityState()
    }

    private func scheduleItemDiscoveryDismissal() {
        itemDiscoveryDismissTask = Task { [weak self] in
            do {
                try await Task.sleep(
                    for: .seconds(30)
                )
            } catch {
                return
            }

            guard !Task.isCancelled, let self else { return }
            isItemDiscoveryPresented = false
            updateActivityState()
        }
    }

    private func scheduleDistanceUpdates() {
        distanceUpdateTask?.cancel()
        distanceUpdateTask = Task { [weak self] in
            while !Task.isCancelled {
                let delay = Int.random(in: 4...7)
                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return
                }

                guard !Task.isCancelled,
                      let self,
                      let activity = self.activity else { return }

                let nextDistance = Self.randomDistance(
                    excluding: currentDistanceCentimeters
                )
                currentDistanceCentimeters = nextDistance
                updateActivityState(activity: activity)
            }
        }
    }

    private func updateActivityState(
        activity suppliedActivity: Activity<OSOWalkActivityAttributes>? = nil,
        alertsUser: Bool = false
    ) {
        guard let activity = suppliedActivity ?? activity,
              let currentDistanceCentimeters else { return }

        let state = OSOWalkActivityAttributes.ContentState(
            distanceCentimeters: currentDistanceCentimeters,
            isItemDiscoveryPresented: isItemDiscoveryPresented,
            latestDiscoveredItemName: latestDiscoveredItemName,
            latestDiscoveredMaterial: latestDiscoveredMaterial,
            discoveredMaterials: discoveredMaterials
        )

        let alertConfiguration: AlertConfiguration? = if alertsUser,
                                                          isItemDiscoveryPresented {
            AlertConfiguration(
                title: "양파카가 재료를 찾았어요",
                body: "\(state.itemDiscoveryMessage)",
                sound: .default
            )
        } else {
            nil
        }

        Task {
            await activity.update(
                ActivityContent(state: state, staleDate: nil),
                alertConfiguration: alertConfiguration
            )
        }
    }

    private static func randomDistance(excluding previousValue: Int? = nil) -> Int {
        var distance = Int.random(in: 20...300)
        while distance == previousValue {
            distance = Int.random(in: 20...300)
        }
        return distance
    }
}
