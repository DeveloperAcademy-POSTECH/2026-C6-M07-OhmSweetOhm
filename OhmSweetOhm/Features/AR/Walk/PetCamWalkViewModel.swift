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
    @Published private(set) var pendingSession: OSOWalkSessionSnapshot?
    @Published private(set) var result: OSOWalkResult?
    @Published private(set) var latestDiscoveredMaterial: OSOWalkMaterial?
    @Published private(set) var discoveryEventID = 0
    @Published private(set) var snackFeedEventID = 0
#if DEBUG
    @Published private(set) var debugDuration: PetCamWalkDebugDuration?
#endif

    private let inventoryStore: OSOMaterialInventoryStore
    private let liveActivityManager: OSOWalkLiveActivityManager
    private let eventStore: OSOTestEventStore
    private var recoveredFinishedDuration: TimeInterval?
    private let sessionStore: OSOWalkSessionStore
    private var sessionID = UUID()
    private var nextDiscoveryIndex = 0
    private var checkpointTask: Task<Void, Never>?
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
        liveActivityManager: OSOWalkLiveActivityManager? = nil,
        sessionStore: OSOWalkSessionStore? = nil,
        eventStore: OSOTestEventStore? = nil
    ) {
        self.inventoryStore = inventoryStore
        self.liveActivityManager = liveActivityManager ?? .shared
        self.eventStore = eventStore ?? .shared
        self.sessionStore = sessionStore ?? OSOWalkSessionStore()
        pendingSession = self.sessionStore.load()
    }

    func start() {
        guard !isActive, pendingSession == nil else { return }
        sessionID = UUID()
        eventStore.record("walk_started")
        nextDiscoveryIndex = 0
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
        checkpoint()
        scheduleMaterialDiscoveries()
        scheduleCheckpoints()
    }

    func resumePendingWalk() {
        guard let saved = pendingSession else { return }
        recoveredFinishedDuration = saved.isFinished ? saved.elapsed : nil
        sessionID = saved.id
        discoveredMaterials = saved.materials
        nextDiscoveryIndex = saved.nextDiscoveryIndex
        startedAt = Date().addingTimeInterval(-saved.elapsed)
        isActive = true
        pendingSession = nil
        if saved.isFinished { finish(); return }
        eventStore.record("walk_resumed", duration: saved.elapsed)
        liveActivityManager.start(startedAt: startedAt!)
        liveActivityManager.replaceItemDiscoveries(with: discoveredMaterials)
        scheduleMaterialDiscoveries()
        scheduleCheckpoints()
    }

    func finishPendingWalk() {
        guard let saved = pendingSession else { return }
        recoveredFinishedDuration = saved.isFinished ? saved.elapsed : nil
        sessionID = saved.id
        discoveredMaterials = saved.materials
        nextDiscoveryIndex = saved.nextDiscoveryIndex
        startedAt = Date().addingTimeInterval(-saved.elapsed)
        isActive = true
        pendingSession = nil
        finish()
    }

    func checkpoint() {
        guard isActive else { return }
        sessionStore.save(OSOWalkSessionSnapshot(
            id: sessionID, elapsed: elapsed, materials: discoveredMaterials,
            nextDiscoveryIndex: nextDiscoveryIndex
        ))
    }

    private var elapsed: TimeInterval {
#if DEBUG
        if let debugDuration { return debugDuration.rawValue }
#endif
        return max(0, Date().timeIntervalSince(startedAt ?? Date()))
    }

    private func scheduleCheckpoints() {
        checkpointTask?.cancel()
        checkpointTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self, self.isActive else { return }
                self.checkpoint()
            }
        }
    }

#if DEBUG
    func setDebugDuration(_ duration: PetCamWalkDebugDuration) {
        guard isActive else { return }
        debugDuration = duration
        discoveryScheduleTask?.cancel()

        discoveredMaterials = makeDiscoveryMaterials(
            count: discoveryCount(for: duration.rawValue)
        )
        nextDiscoveryIndex = [30.0, 300, 900].filter { duration.rawValue >= $0 }.count
        checkpoint()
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
        advanceDiscoveries()
        checkpoint()
        liveActivityManager.dismissItemDiscovery()
    }

    func finish() {
        guard isActive else { return }

        if recoveredFinishedDuration == nil { advanceDiscoveries() }
        let duration = recoveredFinishedDuration ?? elapsed
        let collectedMaterials = makeCollection(
            from: discoveredMaterials
        )
        sessionStore.save(OSOWalkSessionSnapshot(
            id: sessionID, elapsed: duration, materials: discoveredMaterials,
            nextDiscoveryIndex: nextDiscoveryIndex, isFinished: true
        ))
        inventoryStore.add(collectedMaterials, walkID: sessionID)
        eventStore.record("walk_finished", duration: duration,
            count: collectedMaterials.reduce(0) { $0 + $1.amount }, id: sessionID)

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
        checkpointTask?.cancel()
        sessionStore.clear()
        recoveredFinishedDuration = nil
        liveActivityManager.end()
    }

    func dismissResult() {
        result = nil
    }

    func stop() {
        if isActive { eventStore.record("walk_interrupted", outcome: "screen_left", duration: elapsed) }
        checkpoint()
        checkpointTask?.cancel()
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
            let thresholds: [TimeInterval] = [30, 300, 900]
            while !Task.isCancelled {
                guard let self, self.isActive, self.nextDiscoveryIndex < thresholds.count else { return }
                let wait = max(0, thresholds[self.nextDiscoveryIndex] - self.elapsed)
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                guard !Task.isCancelled, self.isActive else { return }
                self.advanceDiscoveries()
            }
        }
    }

    private func advanceDiscoveries() {
        let thresholds: [TimeInterval] = [30, 300, 900]
        while nextDiscoveryIndex < thresholds.count, elapsed >= thresholds[nextDiscoveryIndex] {
            let target: Int
            switch nextDiscoveryIndex {
            case 0: target = 1
            case 1: target = Int.random(in: 1...2)
            default: target = Int.random(in: 2...4)
            }
            nextDiscoveryIndex += 1
            ensureDiscoveryCount(target)
            checkpoint()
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
