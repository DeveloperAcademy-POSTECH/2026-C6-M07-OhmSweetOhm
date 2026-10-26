import Foundation

/// Explicit DEBUG launch fixtures use isolated in-memory storage, never the user's farm.
enum OSOCarePreview {
    static var scenario: String? {
        #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let index = args.firstIndex(of: "-oso-care-preview"), args.indices.contains(index + 1) {
                return args[index + 1]
            }
        #endif
        return nil
    }

    static var initialPanel: OSOHomePanel? {
        guard let scenario else { return nil }
        switch scenario {
        case "growing", "harvest", "drying", "ready", "wateringPanel": return .field
        case "hay", "hayOne", "hayMany", "spoiledHay", "emptyHay": return .hay
        case "hungry", "full": return .alpaca
        default: return OSOHomePanel(rawValue: scenario)
        }
    }

    static var frozenActivityTime: TimeInterval? {
        switch scenario {
        case "aisleUp": 1.4
        case "aisleDown": 37.4
        case "depthRear": 17
        case "depthMiddle": 53
        case "plotSizes": 54
        case "walking": 2
        case "neck": 10
        case "watering", "wateringPanel": 5
        default: nil
        }
    }

    static var frozenHouseVisitTime: TimeInterval? {
        switch scenario {
        case "houseOpening": 3.7
        case "houseEnter": 5.3
        case "houseInside": 9
        case "houseExit": 14.5
        default: nil
        }
    }

    static var initialHouseVisit: OSOHouseVisit? {
        guard frozenHouseVisitTime != nil else { return nil }
        return OSOHouseVisit(originX: 0.5, originY: 0.505)
    }

    @MainActor static func makeStore() -> OSOAlpacaStateStore? {
        #if DEBUG
            guard let scenario else { return nil }
            do {
                let repository = try OSOCareRepository(inMemory: true)
                var state = OSOAlpacaState()
                state.interaction.speechDuration = 180
                state.availableInteractionDuration = 60
                let now = Date.now
                switch scenario {
                case "walking", "growingTwo", "watering", "wateringPanel", "neck":
                    state.farm = .init(
                        phase: .growing, grassQuantity: 2,
                        startedAt: now.addingTimeInterval(-OSOCareRules.growthDuration * 0.6), finishesAt: now.addingTimeInterval(OSOCareRules.growthDuration * 0.4))
                case "harvested":
                    state.farm = .init(
                        phase: .drying, grassQuantity: 2,
                        startedAt: now, finishesAt: now.addingTimeInterval(OSOCareRules.dryingDuration))
                case "growing":
                    state.farm = .init(
                        phase: .growing, grassQuantity: 4,
                        startedAt: now.addingTimeInterval(-OSOCareRules.growthDuration * 0.6), finishesAt: now.addingTimeInterval(OSOCareRules.growthDuration * 0.4))
                case "depthRear", "depthMiddle", "aisleUp", "aisleDown": state.farm = .init(phase: .readyToHarvest, grassQuantity: 6)
                case "harvest": state.farm = .init(phase: .readyToHarvest, grassQuantity: 4)
                case "drying":
                    state.farm = .init(
                        phase: .drying, grassQuantity: 4,
                        startedAt: now.addingTimeInterval(-OSOCareRules.dryingDuration / 2), finishesAt: now.addingTimeInterval(OSOCareRules.dryingDuration / 2))
                case "ready": state.farm = .init(phase: .readyToStore, grassQuantity: 4, finishesAt: now)
                case "hay", "full": state.inventory = .init(quantity: 3, completedAt: now)
                case "meal", "mealOne":
                    state.inventory = .init(quantity: scenario == "mealOne" ? 1 : 3, completedAt: now)
                    state.hunger.value = 80
                case "hayOne": state.inventory = .init(quantity: 1, completedAt: now)
                case "hayMany": state.inventory = .init(quantity: 6, completedAt: now)
                case "spoiledHay": state.inventory = .init(quantity: 6, completedAt: now.addingTimeInterval(-7200))
                case "hungry": state.hunger.value = 80
                default: break
                }
                try repository.save(state)
                return OSOAlpacaStateStore(repository: repository)
            } catch { return nil }
        #else
            return nil
        #endif
    }
}
