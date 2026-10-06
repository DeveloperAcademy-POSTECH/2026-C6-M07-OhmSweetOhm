import Combine
import Foundation

#if DEBUG
enum PetCamWalkDebugDuration: TimeInterval, CaseIterable, Identifiable {
    case thirtySeconds = 30
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case overFifteenMinutes = 901

    var id: Self { self }

    var title: String {
        switch self {
        case .thirtySeconds:
            return "30초"
        case .fiveMinutes:
            return "5분"
        case .fifteenMinutes:
            return "15분"
        case .overFifteenMinutes:
            return "15분+"
        }
    }
}
#endif

@MainActor
final class PetCamWalkViewModel: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var isEndConfirmationPresented = false
    @Published private(set) var result: OSOWalkResult?
    @Published private(set) var latestDiscoveredMaterial: OSOWalkMaterial?
    @Published private(set) var discoveryEventID = 0
    @Published private(set) var snackFeedEventID = 0
#if DEBUG
    @Published private(set) var debugDuration: PetCamWalkDebugDuration?
#endif

    private let inventoryStore: OSOMaterialInventoryStore
    private let liveActivityManager: OSOWalkLiveActivityManager
    private var startedAt: Date?
    private var discoveredMaterials: [OSOWalkMaterial] = []
    private var discoveryScheduleTask: Task<Void, Never>?

    convenience init() {
        self.init(
            inventoryStore: .shared,
            liveActivityManager: .shared
        )
    }

    init(
        inventoryStore: OSOMaterialInventoryStore,
        liveActivityManager: OSOWalkLiveActivityManager = .shared
    ) {
        self.inventoryStore = inventoryStore
        self.liveActivityManager = liveActivityManager
    }

    func start() {
        result = nil
        isEndConfirmationPresented = false
#if DEBUG
        debugDuration = nil
#endif
        let startedAt = Date()
        self.startedAt = startedAt
        discoveredMaterials = []
        latestDiscoveredMaterial = nil
        isActive = true
        liveActivityManager.start(startedAt: startedAt)
        scheduleMaterialDiscoveries()
    }

#if DEBUG
    func setDebugDuration(_ duration: PetCamWalkDebugDuration) {
        guard isActive else { return }
        debugDuration = duration
        discoveryScheduleTask?.cancel()

        discoveredMaterials = makeDiscoveryMaterials(
            count: discoveryCount(for: duration.rawValue)
        )
        liveActivityManager.replaceItemDiscoveries(with: discoveredMaterials)
        if let material = discoveredMaterials.last {
            publishDiscovery(material)
        }
    }
#endif

    func presentEndConfirmation() {
        guard isActive else { return }
        isEndConfirmationPresented = true
    }

    func snackWasDropped() {
        guard isActive else { return }
        snackFeedEventID &+= 1
    }

    func dismissEndConfirmation() {
        isEndConfirmationPresented = false
    }

    func handleAppActivation() {
        guard isActive else { return }
        liveActivityManager.dismissItemDiscovery()
    }

    func finish() {
        guard isActive else { return }

        let measuredDuration = Date().timeIntervalSince(startedAt ?? Date())
#if DEBUG
        let duration = debugDuration?.rawValue ?? measuredDuration
#else
        let duration = measuredDuration
#endif
        let collectedMaterials = makeCollection(
            from: discoveredMaterials
        )
        inventoryStore.add(collectedMaterials)

        result = OSOWalkResult(
            duration: duration,
            materials: collectedMaterials
        )
        isEndConfirmationPresented = false
        isActive = false
        startedAt = nil
        discoveryScheduleTask?.cancel()
        discoveryScheduleTask = nil
        discoveredMaterials = []
        latestDiscoveredMaterial = nil
        liveActivityManager.end()
    }

    func dismissResult() {
        result = nil
    }

    func stop() {
        isEndConfirmationPresented = false
        startedAt = nil
        isActive = false
        discoveryScheduleTask?.cancel()
        discoveryScheduleTask = nil
        discoveredMaterials = []
        latestDiscoveredMaterial = nil
#if DEBUG
        debugDuration = nil
#endif
        liveActivityManager.end()
    }

    private func makeCollection(
        from materials: [OSOWalkMaterial]
    ) -> [OSOCollectedMaterial] {
        var amounts: [OSOWalkMaterial: Int] = [:]
        for material in materials {
            amounts[material, default: 0] += 1
        }

        return OSOWalkMaterial.allCases.compactMap { material in
            guard let amount = amounts[material] else { return nil }
            return OSOCollectedMaterial(
                material: material,
                amount: amount
            )
        }
    }

    private func makeDiscoveryMaterials(count: Int) -> [OSOWalkMaterial] {
        (0..<count).compactMap { _ in
            OSOWalkMaterial.allCases.randomElement()
        }
    }

    private func scheduleMaterialDiscoveries() {
        discoveryScheduleTask?.cancel()
        discoveryScheduleTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return
            }
            guard !Task.isCancelled, let self, isActive else { return }
            ensureDiscoveryCount(1)

            do {
                try await Task.sleep(for: .seconds(270))
            } catch {
                return
            }
            guard !Task.isCancelled, isActive else { return }
            ensureDiscoveryCount(Int.random(in: 1...2))

            do {
                try await Task.sleep(for: .seconds(600))
            } catch {
                return
            }
            guard !Task.isCancelled, isActive else { return }
            ensureDiscoveryCount(Int.random(in: 2...4))
        }
    }

    private func ensureDiscoveryCount(_ targetCount: Int) {
        guard isActive else { return }

        while discoveredMaterials.count < targetCount {
            guard let material = OSOWalkMaterial.allCases.randomElement() else {
                return
            }
            discoveredMaterials.append(material)
            liveActivityManager.showItemDiscovery(material: material)
            publishDiscovery(material)
        }
    }

    private func publishDiscovery(_ material: OSOWalkMaterial) {
        latestDiscoveredMaterial = material
        discoveryEventID &+= 1
    }

    private func discoveryCount(for duration: TimeInterval) -> Int {
        switch max(0, duration) {
        case ..<30:
            return 0
        case ..<300:
            return 1
        case ..<900:
            return Int.random(in: 1...2)
        default:
            return Int.random(in: 2...4)
        }
    }
}
