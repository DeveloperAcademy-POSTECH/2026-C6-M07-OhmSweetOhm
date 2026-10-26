import Foundation

nonisolated enum OSOCareRules {
    static let interactionPerGrass: TimeInterval = 30
    static let growthDuration: TimeInterval = 6 * 3600
    static let dryingDuration: TimeInterval = 3600
    static let interactionCommitInterval: TimeInterval = 5
    static let hungerInterval: TimeInterval = 600
    static let hayNutrition: Double = 15
    static let hayCapacity = 6
    static let hayLifetime: TimeInterval = 2 * 3600
    static let plotCount = 6
}

nonisolated struct OSOInteractionData: Codable, Equatable {
    var speechDuration: TimeInterval = 0
    var pettingDuration: TimeInterval = 0
    var duration: TimeInterval { speechDuration + pettingDuration }
}

nonisolated struct OSOInteractionEvent: Codable {
    let id: UUID
    let startedAt: Date
    let endedAt: Date
    let data: OSOInteractionData
}

nonisolated enum OSOHungerState: String, Codable {
    case full, normal, hungry
}

nonisolated struct OSOHungerData: Codable, Equatable {
    var value: Double = 30
    var lastUpdatedAt: Date = .now
    var state: OSOHungerState { value <= 30 ? .full : value < 70 ? .normal : .hungry }
}

nonisolated enum OSOFarmPhase: String, Codable {
    case empty, growing, readyToHarvest, drying, readyToStore
}

nonisolated struct OSOFarmState: Codable, Equatable {
    var phase: OSOFarmPhase = .empty
    var grassQuantity: Int = 0
    var startedAt: Date?
    var finishesAt: Date?

    /// Harvested grass remains a drying batch, but no longer occupies the soil.
    var occupiedPlotCount: Int {
        phase == .growing || phase == .readyToHarvest ? min(OSOCareRules.plotCount, max(0, grassQuantity)) : 0
    }

    func containsCrop(at index: Int) -> Bool {
        index >= 0 && index < occupiedPlotCount
    }

    var hayExpiresAt: Date? {
        phase == .readyToStore ? (finishesAt ?? .distantPast).addingTimeInterval(OSOCareRules.hayLifetime) : nil
    }
    func hayIsSpoiled(at now: Date) -> Bool { hayExpiresAt.map { now >= $0 } ?? false }

    func progress(at now: Date) -> Double {
        if phase == .readyToHarvest || phase == .readyToStore { return 1 }
        guard let start = startedAt, let end = finishesAt, end > start else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }
}

nonisolated struct OSOHayBale: Codable, Equatable, Identifiable {
    var id = UUID()
    let completedAt: Date
    var expiresAt: Date { completedAt.addingTimeInterval(OSOCareRules.hayLifetime) }
    func isSpoiled(at now: Date) -> Bool { now >= expiresAt }
}

nonisolated struct OSOHayInventory: Codable, Equatable {
    private(set) var bales: [OSOHayBale] = []
    var hayQuantity: Int { bales.count }
    var freeSlots: Int { max(0, OSOCareRules.hayCapacity - hayQuantity) }
    func edibleQuantity(at now: Date) -> Int { bales.filter { !$0.isSpoiled(at: now) }.count }
    func spoiledQuantity(at now: Date) -> Int { hayQuantity - edibleQuantity(at: now) }
    func nextExpiry(at now: Date) -> Date? { bales.first { !$0.isSpoiled(at: now) }?.expiresAt }
    init(quantity: Int = 0, completedAt: Date = .now) {
        bales = (0..<min(OSOCareRules.hayCapacity, max(0, quantity))).map { _ in OSOHayBale(completedAt: completedAt) }
    }
    mutating func add(_ count: Int, completedAt: Date) -> Int {
        let accepted = min(freeSlots, max(0, count))
        bales += (0..<accepted).map { _ in OSOHayBale(completedAt: completedAt) }
        bales.sort { $0.completedAt < $1.completedAt }
        return accepted
    }
    mutating func consume(at now: Date) -> Bool {
        guard let index = bales.firstIndex(where: { !$0.isSpoiled(at: now) }) else { return false }
        bales.remove(at: index)
        return true
    }
    mutating func discardSpoiled(at now: Date) { bales.removeAll { $0.isSpoiled(at: now) } }
    private enum CodingKeys: String, CodingKey { case bales, hayQuantity }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let saved = try values.decodeIfPresent([OSOHayBale].self, forKey: .bales) {
            self.init()
            bales = Array(saved.sorted { $0.completedAt < $1.completedAt }.prefix(OSOCareRules.hayCapacity))
        } else {
            // Old counts have no completion time: keep up to six as spoiled, for explicit disposal.
            self.init(quantity: try values.decodeIfPresent(Int.self, forKey: .hayQuantity) ?? 0, completedAt: .distantPast)
        }
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(bales, forKey: .bales)
    }
}

nonisolated struct OSOAlpacaState: Codable, Equatable {
    var schemaVersion = 2
    var interaction = OSOInteractionData()
    var availableInteractionDuration: TimeInterval = 0
    var hunger = OSOHungerData()
    var farm = OSOFarmState()
    var inventory = OSOHayInventory()
    var processedEventIDs: Set<UUID> = []
    var totalInteractionDuration: TimeInterval { interaction.duration }
    var plantableQuantity: Int { Int(availableInteractionDuration / OSOCareRules.interactionPerGrass) }
    var nextPlantingQuantity: Int { min(OSOCareRules.plotCount, plantableQuantity) }

    mutating func refresh(at now: Date) {
        let elapsed = max(0, now.timeIntervalSince(hunger.lastUpdatedAt))
        let steps = floor(elapsed / OSOCareRules.hungerInterval)
        if steps > 0 {
            hunger.value = min(100, hunger.value + steps)
            // Preserve the partial ten-minute interval across refreshes and feeding.
            hunger.lastUpdatedAt.addTimeInterval(steps * OSOCareRules.hungerInterval)
        }
        if let finish = farm.finishesAt, now >= finish {
            if farm.phase == .growing { farm.phase = .readyToHarvest }
            if farm.phase == .drying { farm.phase = .readyToStore }
        }
    }
}

nonisolated enum OSOCareCommand {
    case interactionRecorded(OSOInteractionEvent)
    case plantRequested
    case harvestRequested
    case storeHayRequested
    case discardSpoiledHayRequested
    case feedHayRequested
    case carrotProvided
}

nonisolated enum OSOCareError: LocalizedError {
    case invalidInteraction, insufficientInteraction, invalidPhase, insufficientHay, haySpaceFull, spoiledHay, unavailableStorage
    var errorDescription: String? {
        switch self {
        case .invalidInteraction: "교감 시간을 확인해 주세요."
        case .insufficientInteraction: "양파카와 30초 이상 교감하면 씨앗을 심을 수 있어요."
        case .invalidPhase: "아직 이 작업을 할 수 없어요. 현재 밭 상태를 확인해 주세요."
        case .insufficientHay: "먹을 수 있는 건초가 없어요. 상한 건초는 버려 주세요."
        case .haySpaceFull: "식사 공간에는 최대 6개만 쌓을 수 있어요. 공간을 비워 주세요."
        case .spoiledHay: "완성 후 2시간이 지나 건초가 상했어요. 버리고 새로 만들어 주세요."
        case .unavailableStorage: "생활 기록을 열지 못했어요. 앱을 다시 실행해 주세요."
        }
    }
}

extension OSOAlpacaState {
    /// Operates on a candidate value; callers publish only after persistence succeeds.
    mutating func apply(_ command: OSOCareCommand, id: UUID, at now: Date) throws -> Bool {
        if processedEventIDs.contains(id) { return false }
        refresh(at: now)
        switch command {
        case .interactionRecorded(let event):
            let data = event.data
            let span = event.endedAt.timeIntervalSince(event.startedAt)
            guard event.id == id, span.isFinite, span >= 0,
                data.speechDuration.isFinite, data.pettingDuration.isFinite,
                data.speechDuration >= 0, data.pettingDuration >= 0,
                data.speechDuration <= span + 0.1, data.pettingDuration <= span + 0.1,
                data.duration > 0
            else { throw OSOCareError.invalidInteraction }
            interaction.speechDuration += data.speechDuration
            interaction.pettingDuration += data.pettingDuration
            availableInteractionDuration += data.duration
        case .plantRequested:
            guard farm.phase == .empty else { throw OSOCareError.invalidPhase }
            let quantity = nextPlantingQuantity
            guard quantity > 0 else { throw OSOCareError.insufficientInteraction }
            availableInteractionDuration -= Double(quantity) * OSOCareRules.interactionPerGrass
            farm = OSOFarmState(
                phase: .growing, grassQuantity: quantity,
                startedAt: now, finishesAt: now.addingTimeInterval(OSOCareRules.growthDuration))
        case .harvestRequested:
            guard farm.phase == .readyToHarvest else { throw OSOCareError.invalidPhase }
            farm.phase = .drying
            farm.startedAt = now
            farm.finishesAt = now.addingTimeInterval(OSOCareRules.dryingDuration)
        case .storeHayRequested:
            guard farm.phase == .readyToStore else { throw OSOCareError.invalidPhase }
            guard !farm.hayIsSpoiled(at: now) else { throw OSOCareError.spoiledHay }
            guard inventory.freeSlots > 0 else { throw OSOCareError.haySpaceFull }
            guard let completedAt = farm.finishesAt else { throw OSOCareError.invalidPhase }
            let accepted = inventory.add(farm.grassQuantity, completedAt: completedAt)
            farm.grassQuantity -= accepted
            if farm.grassQuantity == 0 { farm = OSOFarmState() }
        case .discardSpoiledHayRequested:
            inventory.discardSpoiled(at: now)
            if farm.hayIsSpoiled(at: now) { farm = OSOFarmState() }
        case .feedHayRequested:
            guard inventory.consume(at: now) else { throw OSOCareError.insufficientHay }
            hunger.value = max(0, hunger.value - OSOCareRules.hayNutrition)
        case .carrotProvided: break
        }
        processedEventIDs.insert(id)
        return true
    }
}
