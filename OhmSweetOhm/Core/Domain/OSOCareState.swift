import Foundation

// 농장과 돌봄의 데이터·규칙을 정의한다. 화면 갱신과 실제 저장은 Store와 Repository가 담당한다.
/// 농장 수치의 기준값. TimeInterval 값의 단위는 초다.
nonisolated enum OSOCareRules {
    /// 씨앗 하나를 심는 데 필요한 교감 시간.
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

/// 말하기·쓰다듬기로 쌓은 교감 시간. 두 행동이 겹친 시간도 각각 합산한다.
nonisolated struct OSOInteractionData: Codable, Equatable {
    var speechDuration: TimeInterval = 0
    var pettingDuration: TimeInterval = 0
    var duration: TimeInterval { speechDuration + pettingDuration }
}

/// 측정한 교감 구간 한 건. id는 저장 재시도 시 중복 적립을 막는 데 사용한다.
nonisolated struct OSOInteractionEvent: Codable {
    let id: UUID
    let startedAt: Date
    let endedAt: Date
    let data: OSOInteractionData
}

/// 기본 표정과 안내에 사용하는 배고픔 단계.
nonisolated enum OSOHungerState: String, Codable {
    case full, normal, hungry
}

/// value는 0일 때 배부르고 100일 때 가장 배고프다. 화면의 포만감은 100 - value다.
nonisolated struct OSOHungerData: Codable, Equatable {
    var value: Double = 30
    var lastUpdatedAt: Date = .now
    var state: OSOHungerState { value <= 30 ? .full : value < 70 ? .normal : .hungry }
}

/// 빈 밭 → 성장 → 수확 가능 → 건조 → 보관 가능 순서로 진행한다.
nonisolated enum OSOFarmPhase: String, Codable {
    case empty, growing, readyToHarvest, drying, readyToStore
}

/// 한 번에 심은 풀 묶음의 상태. 수확 후에도 같은 묶음의 건조·보관을 추적한다.
nonisolated struct OSOFarmState: Codable, Equatable {
    var phase: OSOFarmPhase = .empty
    var grassQuantity: Int = 0
    var startedAt: Date?
    var finishesAt: Date?

    /// 수확한 풀은 건조 상태로 남지만 화면의 밭 칸은 더 이상 차지하지 않는다.
    var occupiedPlotCount: Int {
        phase == .growing || phase == .readyToHarvest ? min(OSOCareRules.plotCount, max(0, grassQuantity)) : 0
    }

    func containsCrop(at index: Int) -> Bool {
        index >= 0 && index < occupiedPlotCount
    }

    /// 보관 버튼을 누른 시각이 아니라 건조가 완료된 시각부터 유통 시간을 계산한다.
    var hayExpiresAt: Date? {
        phase == .readyToStore ? (finishesAt ?? .distantPast).addingTimeInterval(OSOCareRules.hayLifetime) : nil
    }
    func hayIsSpoiled(at now: Date) -> Bool { hayExpiresAt.map { now >= $0 } ?? false }

    /// 현재 성장 또는 건조 진행률을 0~1로 반환한다.
    func progress(at now: Date) -> Double {
        if phase == .readyToHarvest || phase == .readyToStore { return 1 }
        guard let start = startedAt, let end = finishesAt, end > start else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }
}

/// 건초 한 개의 완료 시각과 만료 시각. 재고마다 신선도를 따로 계산한다.
nonisolated struct OSOHayBale: Codable, Equatable, Identifiable {
    var id = UUID()
    let completedAt: Date
    var expiresAt: Date { completedAt.addingTimeInterval(OSOCareRules.hayLifetime) }
    func isSpoiled(at now: Date) -> Bool { now >= expiresAt }
}

/// 신선한 건초와 상한 건초를 함께 보관한다. 상한 건초도 버리기 전에는 공간을 차지한다.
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
    /// 남은 공간만큼 추가하고, 실제로 보관한 수량을 반환한다.
    mutating func add(_ count: Int, completedAt: Date) -> Int {
        let accepted = min(freeSlots, max(0, count))
        bales += (0..<accepted).map { _ in OSOHayBale(completedAt: completedAt) }
        bales.sort { $0.completedAt < $1.completedAt }
        return accepted
    }
    /// 완료 시각이 오래된 신선한 건초부터 한 개 소비한다. 먹을 수 없으면 false다.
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
            // 구버전의 수량 기록에는 완료 시각이 없다. 최대 6개를 상한 상태로 복원해 직접 버리게 한다.
            self.init(quantity: try values.decodeIfPresent(Int.self, forKey: .hayQuantity) ?? 0, completedAt: .distantPast)
        }
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(bales, forKey: .bales)
    }
}

/// 저장·복원하는 전체 생활 상태. 애니메이션·센서 원본·일시적인 눈 표현은 포함하지 않는다.
nonisolated struct OSOAlpacaState: Codable, Equatable {
    var schemaVersion = 2
    var interaction = OSOInteractionData()
    /// 누적 교감 중 아직 파종에 사용하지 않은 시간.
    var availableInteractionDuration: TimeInterval = 0
    var hunger = OSOHungerData()
    var farm = OSOFarmState()
    var inventory = OSOHayInventory()
    /// 이미 반영한 요청 ID. 같은 ID로 재시도해도 재고나 교감이 중복 변경되지 않는다.
    var processedEventIDs: Set<UUID> = []
    var totalInteractionDuration: TimeInterval { interaction.duration }
    var plantableQuantity: Int { Int(availableInteractionDuration / OSOCareRules.interactionPerGrass) }
    var nextPlantingQuantity: Int { min(OSOCareRules.plotCount, plantableQuantity) }

    /// 저장 시각과 현재 시각의 차이로 배고픔·성장·건조를 갱신한다. 앱을 닫아 둔 시간도 반영한다.
    mutating func refresh(at now: Date) {
        let elapsed = max(0, now.timeIntervalSince(hunger.lastUpdatedAt))
        let steps = floor(elapsed / OSOCareRules.hungerInterval)
        if steps > 0 {
            hunger.value = min(100, hunger.value + steps)
            // 지난 10분 단위만 반영하고 나머지 시간을 남겨, 잦은 갱신으로 시간이 유실되지 않게 한다.
            hunger.lastUpdatedAt.addTimeInterval(steps * OSOCareRules.hungerInterval)
        }
        if let finish = farm.finishesAt, now >= finish {
            if farm.phase == .growing { farm.phase = .readyToHarvest }
            if farm.phase == .drying { farm.phase = .readyToStore }
        }
    }
}

/// 화면이나 서비스가 요청할 수 있는 생활 상태 변경. 처리 규칙은 apply에서 검증한다.
nonisolated enum OSOCareCommand {
    case interactionRecorded(OSOInteractionEvent)
    case plantRequested
    case harvestRequested
    case storeHayRequested
    case discardSpoiledHayRequested
    case feedHayRequested
    case carrotProvided
}

/// 규칙을 만족하지 못하거나 저장소를 사용할 수 없을 때 표시할 오류.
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
    /// 후보 상태에 명령을 적용한다. Store는 저장 성공 후에만 이 상태를 화면에 발행한다.
    /// 이미 처리한 ID면 false, 적용에 성공하면 true, 잘못된 요청이면 오류를 반환한다.
    mutating func apply(_ command: OSOCareCommand, id: UUID, at now: Date) throws -> Bool {
        if processedEventIDs.contains(id) { return false }
        refresh(at: now)
        switch command {
        case .interactionRecorded(let event):
            // 측정값이 실제 구간 길이를 넘거나 유효하지 않으면 교감을 적립하지 않는다.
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
            // 이번에 심는 수량만큼 교감을 차감하고 남은 교감은 다음 파종에 사용한다.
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
            // 공간이 부족하면 일부만 보관하고 나머지는 현재 묶음에 남긴다.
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
        // 당근은 행복 반응용 이벤트다. 영양·재고는 바꾸지 않고 처리 ID만 기록한다.
        case .carrotProvided: break
        }
        processedEventIDs.insert(id)
        return true
    }
}
