import Foundation

@MainActor
private final class ScriptedCareRepository: OSOCarePersisting {
    var snapshot: OSOAlpacaState?
    var fails = false
    var writes = 0
    func load() throws -> OSOAlpacaState? { snapshot }
    func save(_ state: OSOAlpacaState) throws {
        if fails { throw OSOCareError.unavailableStorage }
        snapshot = state
        writes += 1
    }
}

@main
struct CareStateChecks {
    @MainActor
    static func main() throws {
        #if DEBUG
        let debugRepository = ScriptedCareRepository()
        let debugStore = OSOAlpacaStateStore(repository: debugRepository)
        let debugNow = Date.now
        precondition(debugStore.debugFarm(.collectSeed, at: debugNow))
        precondition(debugStore.debugFarm(.collectSeed, at: debugNow))
        precondition(debugStore.state.plantableQuantity == 2)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(debugStore.state.farm.occupiedPlotCount == 2 && debugStore.state.plantableQuantity == 0)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(abs(debugStore.state.farm.progress(at: debugNow) - 0.6) < 0.001)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(debugStore.state.farm.phase == .readyToHarvest)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(debugStore.state.farm.phase == .drying && debugStore.state.farm.occupiedPlotCount == 0)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(debugStore.state.farm.phase == .readyToStore)
        precondition(debugStore.debugFarm(.advance, at: debugNow))
        precondition(debugStore.state.inventory.hayQuantity == 2 && debugStore.state.farm.phase == .empty)
        precondition(debugRepository.snapshot == debugStore.state)
        let debugBeforeFailure = debugStore.state
        debugRepository.fails = true
        precondition(!debugStore.debugFarm(.collectSeed, at: debugNow))
        precondition(debugStore.state == debugBeforeFailure)
        print("PASS: two-button debug farm cycle, exact seed/harvest quantities, transactional failure")
        #endif
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        var state = OSOAlpacaState()
        state.hunger.lastUpdatedAt = start
        let event = OSOInteractionEvent(id: UUID(), startedAt: start,
                                        endedAt: start.addingTimeInterval(35),
                                        data: .init(speechDuration: 35, pettingDuration: 30))
        try check(state.apply(.interactionRecorded(event), id: event.id, at: start), "record interaction")
        try check(!state.apply(.interactionRecorded(event), id: event.id, at: start), "duplicate ignored")
        precondition(state.totalInteractionDuration == 65)
        try check(state.apply(.plantRequested, id: UUID(), at: start), "plant")
        precondition(state.farm.grassQuantity == 2 && state.availableInteractionDuration == 5)
        precondition(state.farm.occupiedPlotCount == 2)
        precondition((0..<6).filter { state.farm.containsCrop(at: $0) } == [0, 1])
        precondition(!state.farm.containsCrop(at: -1) && !state.farm.containsCrop(at: 6))
        precondition(state.totalInteractionDuration == 65)
        let beforeFailedHarvest = state
        do {
            _ = try state.apply(.harvestRequested, id: UUID(), at: start)
            preconditionFailure("early harvest succeeded")
        } catch OSOCareError.invalidPhase {}
        precondition(state == beforeFailedHarvest)
        let grownAt = start.addingTimeInterval(OSOCareRules.growthDuration)
        let hayAt = grownAt.addingTimeInterval(OSOCareRules.dryingDuration)
        precondition(OSOCareRules.growthDuration == 21600 && OSOCareRules.dryingDuration == 3600)
        state.refresh(at: grownAt.addingTimeInterval(-1))
        precondition(state.farm.phase == .growing)
        state.refresh(at: grownAt)
        precondition(state.farm.phase == .readyToHarvest)
        try check(state.apply(.harvestRequested, id: UUID(), at: grownAt), "harvest")
        precondition(state.farm.occupiedPlotCount == 0 && state.farm.grassQuantity == 2)
        state.refresh(at: hayAt.addingTimeInterval(-1))
        precondition(state.farm.phase == .drying)
        state.refresh(at: hayAt)
        precondition(state.farm.phase == .readyToStore)
        let storeID = UUID()
        try check(state.apply(.storeHayRequested, id: storeID, at: hayAt), "store hay")
        try check(!state.apply(.storeHayRequested, id: storeID, at: hayAt), "no double inventory")
        precondition(state.inventory.hayQuantity == 2 && state.farm.phase == .empty)
        let foodID = UUID()
        let hungerBeforeFood = state.hunger.value
        try check(state.apply(.feedHayRequested, id: foodID, at: hayAt), "feed")
        precondition(state.hunger.value == hungerBeforeFood - 15 && state.inventory.hayQuantity == 1)
        try check(!state.apply(.feedHayRequested, id: foodID, at: hayAt), "no double feeding")
        var hungerClock = OSOAlpacaState()
        hungerClock.hunger.lastUpdatedAt = start
        hungerClock.refresh(at: start.addingTimeInterval(650))
        precondition(hungerClock.hunger.value == 31 && hungerClock.hunger.lastUpdatedAt == start.addingTimeInterval(600))
        hungerClock.refresh(at: start.addingTimeInterval(1_199))
        precondition(hungerClock.hunger.value == 31)
        hungerClock.refresh(at: start.addingTimeInterval(1_200))
        precondition(hungerClock.hunger.value == 32)
        hungerClock.refresh(at: start.addingTimeInterval(100_000))
        precondition(hungerClock.hunger.value == 100)
        precondition(OSOHungerData(value: 30).state == .full)
        precondition(OSOHungerData(value: 30.1).state == .normal)
        precondition(OSOHungerData(value: 70).state == .hungry)

        // A farm never opened by a view still completes after a serialized relaunch.
        var unattended = OSOAlpacaState()
        unattended.farm = .init(phase: .growing, grassQuantity: 4, startedAt: start,
                               finishesAt: start.addingTimeInterval(OSOCareRules.growthDuration))
        let serialized = try JSONEncoder().encode(unattended)
        var restored = try JSONDecoder().decode(OSOAlpacaState.self, from: serialized)
        restored.refresh(at: start.addingTimeInterval(86400 * 3))
        precondition(restored.farm.phase == .readyToHarvest && restored.farm.grassQuantity == 4)

        var manySeeds = OSOAlpacaState()
        manySeeds.availableInteractionDuration = 245
        precondition(manySeeds.plantableQuantity == 8 && manySeeds.nextPlantingQuantity == 6)
        try check(manySeeds.apply(.plantRequested, id: UUID(), at: start), "six-plot capacity")
        precondition(manySeeds.farm.grassQuantity == 6 && manySeeds.availableInteractionDuration == 65)

        let twoPlots = OSOFarmState(phase: .growing, grassQuantity: 2)
        let firstWater = OSOFarmLife.sample(elapsed: 5, farm: twoPlots, hungry: false)
        let secondWater = OSOFarmLife.sample(elapsed: 17, farm: twoPlots, hungry: false)
        let emptyPlot = OSOFarmLife.sample(elapsed: 29, farm: twoPlots, hungry: false)
        precondition(firstWater.watering && firstWater.plotIndex == 0)
        precondition(secondWater.watering && secondWater.plotIndex == 1)
        precondition(!emptyPlot.watering && emptyPlot.emoji == nil)
        precondition(OSOFarmLife.sample(elapsed: 2, farm: twoPlots, hungry: false).walking)
        precondition(OSOFarmLife.sample(elapsed: 10, farm: twoPlots, hungry: false).stretching > 0.99)
        precondition(OSOFarmLife.sample(elapsed: 5, farm: .init(phase: .drying, grassQuantity: 2), hungry: false).watering == false)

        // The route must follow the same layout anchor as both rows of plots.
        for rowY in [0.60, 0.66, 0.70] {
            let rearLane = OSOFarmLife.walkingGroundY(0, lowerRowY: rowY)
            let upperPlots = OSOFarmLife.plotDepthY(0, lowerRowY: rowY)
            let middleLane = OSOFarmLife.walkingGroundY(3, lowerRowY: rowY)
            let lowerPlots = OSOFarmLife.plotDepthY(3, lowerRowY: rowY)
            precondition(0.47 < rearLane && rearLane < upperPlots && upperPlots < middleLane && middleLane < lowerPlots,
                         "front-to-back: lower plots, middle lane, upper plots, rear lane, house")
            for index in 0..<6 {
                let plot = OSOFarmLife.plotPosition(index, lowerRowY: rowY)
                let arrived = OSOFarmLife.sample(elapsed: Double(index * 12 + 5), farm: twoPlots,
                                                 hungry: false, lowerRowY: rowY)
                precondition(abs(arrived.x - plot.x) < 0.000001)
                precondition(abs(arrived.y + 0.09 - plot.y) < 0.000001)
            }
            precondition(abs(OSOFarmLife.plotPosition(3, lowerRowY: rowY).y - rowY) < 0.000001)
        }

        // Dense samples must cross the planted band only through either gap, in both directions.
        for rowY in [0.60, 0.66, 0.70] {
            let rear = OSOFarmLife.walkingGroundY(0, lowerRowY: rowY)
            let middle = OSOFarmLife.walkingGroundY(3, lowerRowY: rowY)
            func checkAisle(_ point: OSOFarmLife.Point) {
                if point.y > rear + 0.000001 && point.y < middle - 0.000001 {
                    precondition(OSOFarmLife.aisles.contains { abs($0-point.x) < 0.000001 }, "route crossed a planted plot")
                }
            }
            for pair in [(2,3),(5,0),(1,4),(4,1)] {
                let a = OSOFarmLife.plotPosition(pair.0, lowerRowY: rowY)
                let b = OSOFarmLife.plotPosition(pair.1, lowerRowY: rowY)
                let from = OSOFarmLife.Point(x: a.x, y: OSOFarmLife.walkingGroundY(pair.0, lowerRowY: rowY))
                let to = OSOFarmLife.Point(x: b.x, y: OSOFarmLife.walkingGroundY(pair.1, lowerRowY: rowY))
                precondition(OSOFarmLife.travel(from: from, to: to, progress: 0, lowerRowY: rowY).point == from)
                let end = OSOFarmLife.travel(from: from, to: to, progress: 1, lowerRowY: rowY).point
                precondition(hypot(end.x-to.x, end.y-to.y) < 0.000001)
                var previous = from
                for step in 0...1000 {
                    let motion = OSOFarmLife.travel(from: from, to: to, progress: Double(step)/1000, lowerRowY: rowY)
                    checkAisle(motion.point)
                    precondition(hypot(motion.point.x-previous.x, motion.point.y-previous.y) < 0.002, "route teleported at a corner")
                    previous = motion.point
                }
            }
            for step in 0...7200 {
                let activity = OSOFarmLife.sample(elapsed: Double(step)/100, farm: twoPlots, hungry: false, lowerRowY: rowY)
                checkAisle(.init(x: activity.x, y: activity.y + 0.06))
            }
            let routedMeal = OSOFarmMeal(originX: 0.49, originY: middle - 0.06, lowerRowY: rowY)
            for step in 0...1100 { checkAisle(routedMeal.travel(at: Double(step)/100).point) }
            // The same planner protects the house approach and return.
            for step in 0...1000 {
                checkAisle(OSOFarmLife.travel(from: .init(x: 0.49, y: middle), to: .init(x: 0.23, y: rear - 0.04),
                                             progress: Double(step)/1000, lowerRowY: rowY).point)
            }
        }
        print("PASS: aisle-only lane crossings, continuous corners, full farm cycle, meals and house approach")

        precondition(OSOFarmSoundCue.select(active: false, eating: true, sleeping: true, happy: true, stretching: true) == .silent)
        precondition(OSOFarmSoundCue.select(active: true, eating: true, sleeping: false, happy: true, stretching: true) == .eating)
        precondition(OSOFarmSoundCue.select(active: true, eating: false, sleeping: true, happy: false, stretching: false) == .sleeping)
        precondition(OSOFarmSoundCue.select(active: true, eating: false, sleeping: false, happy: true, stretching: true) == .happy)
        precondition(OSOFarmSoundCue.select(active: true, eating: false, sleeping: false, happy: false, stretching: true) == .neckStretch)
        precondition(OSOFarmSoundCue.select(active: true, eating: false, sleeping: false, happy: false, stretching: false) == .silent)
        for cue in OSOFarmSoundCue.allCases {
            if let resource = cue.resource {
                precondition(FileManager.default.fileExists(atPath: "OhmSweetOhm/Resources/Audio/\(resource).wav"))
            }
        }
        let houseVisit = OSOHouseVisit(originX: 0.5, originY: 0.445)
        precondition(houseVisit.sample(at: 0).phase == .approach)
        precondition(houseVisit.sample(at: 3).phase == .openingToEnter)
        precondition(houseVisit.sample(at: 4).doorOpen == 1)
        precondition(houseVisit.sample(at: 5.5).phase == .entering)
        precondition(houseVisit.sample(at: 8).phase == .resting && houseVisit.sample(at: 8).doorOpen == 0)
        precondition(houseVisit.sample(at: 12).phase == .openingToExit)
        precondition(houseVisit.sample(at: 13).doorOpen == 1)
        precondition(houseVisit.sample(at: 15).phase == .exiting)
        precondition(houseVisit.sample(at: 17).doorOpen == 0)
        precondition(houseVisit.sample(at: 20).phase == .returning && houseVisit.sample(at: 20).progress == 1)
        for t in stride(from: 0.0, through: 20, by: 0.05) {
            let sample = houseVisit.sample(at: t)
            precondition((0...1).contains(sample.doorOpen))
            if sample.phase == .entering || sample.phase == .exiting {
                precondition(sample.doorOpen == 1, "the door must stay fully open while the alpaca crosses")
            }
        }

        // The waiting animal must clear the complete door sweep, not just the closed leaf.
        // A 0.30-radius envelope exceeds this visit model's half-width/depth in house units.
        for angle in stride(from: 0.0, through: Double(OSOHouseVisit.doorAngle), by: 0.01) {
            let ax = -0.355, az = 0.0
            let dx = 0.71 * cos(angle), dz = 0.71 * sin(angle)
            for waitingZ in [Double(OSOHouseVisit.outsideDistance), Double(OSOHouseVisit.insideDistance)] {
                let projection = min(1, max(0, ((-ax) * dx + (waitingZ - az) * dz) / (dx * dx + dz * dz)))
                let distance = hypot(ax + projection * dx, az + projection * dz - waitingZ)
                precondition(distance > 0.34, "the door sweep must clear the animal and leaf thickness")
            }
        }

        // Eating must reach the trough before chewing, and remove only one persisted bale.
        var meal = OSOFarmMeal(originX: 0.2, originY: 0.45)
        precondition(meal.position.x == 0.2 && !meal.isEating)
        meal.elapsed = 3
        precondition(meal.isEating && abs(meal.position.x - OSOFarmMeal.trough.x) < 0.00001)
        let mealInventory = state.inventory.hayQuantity
        meal.elapsed = 7.9
        precondition(meal.isEating && state.inventory.hayQuantity == mealInventory)
        meal.elapsed = 8
        precondition(!meal.isEating && !meal.isFinished)
        try check(state.apply(.feedHayRequested, id: meal.id, at: hayAt.addingTimeInterval(100)), "meal bite")
        try check(!state.apply(.feedHayRequested, id: meal.id, at: hayAt.addingTimeInterval(100)), "meal no duplicate bite")
        precondition(state.inventory.hayQuantity == mealInventory - 1)
        meal.elapsed = 11
        precondition(meal.isFinished && abs(meal.position.x - meal.originX) < 0.00001)

        let baleSize = SIMD3<Float>(1.2, 0.7, 0.75)
        precondition(OSOHayStackLayout.bounds(quantity: 0, baleSize: baleSize) == nil)
        let singleBounds = OSOHayStackLayout.bounds(quantity: 1, baleSize: baleSize)!
        let singleSize = singleBounds.max - singleBounds.min
        for axis in 0..<3 { precondition(abs(singleSize[axis] - baleSize[axis]) < 0.0001) }
        let positions = (0..<OSOCareRules.hayCapacity).map { OSOHayStackLayout.position(index: $0, baleSize: baleSize) }
        precondition(Set(positions).count == 6)
        precondition(positions[2].y > positions[0].y + baleSize.y)
        let fullBounds = OSOHayStackLayout.bounds(quantity: 6, baleSize: baleSize)!
        for position in positions {
            precondition(position.y >= fullBounds.min.y && position.y + baleSize.y <= fullBounds.max.y)
        }

        // Storage must not reset the completion timestamp, and overflow remains in the drying batch.
        var capacity = OSOAlpacaState()
        capacity.hunger.lastUpdatedAt = start
        capacity.inventory = .init(quantity: 5, completedAt: start)
        capacity.farm = .init(phase: .readyToStore, grassQuantity: 4, finishesAt: start)
        try check(capacity.apply(.storeHayRequested, id: UUID(), at: start.addingTimeInterval(100)), "partial storage")
        precondition(capacity.inventory.hayQuantity == 6 && capacity.farm.grassQuantity == 3)
        precondition(capacity.inventory.bales.allSatisfy { $0.completedAt == start })
        do {
            _ = try capacity.apply(.storeHayRequested, id: UUID(), at: start.addingTimeInterval(101))
            preconditionFailure("overfilled trough")
        } catch OSOCareError.haySpaceFull {}
        try check(capacity.apply(.feedHayRequested, id: UUID(), at: start.addingTimeInterval(102)), "make one slot")
        try check(capacity.apply(.storeHayRequested, id: UUID(), at: start.addingTimeInterval(103)), "fill one slot")
        precondition(capacity.inventory.hayQuantity == 6 && capacity.farm.grassQuantity == 2)
        let expiry = start.addingTimeInterval(7200)
        precondition(capacity.inventory.edibleQuantity(at: expiry.addingTimeInterval(-0.001)) == 6)
        precondition(capacity.inventory.edibleQuantity(at: expiry) == 0)
        var expectedAtExpiry = capacity
        expectedAtExpiry.refresh(at: expiry)
        do {
            _ = try capacity.apply(.feedHayRequested, id: UUID(), at: expiry)
            preconditionFailure("spoiled hay was fed")
        } catch OSOCareError.insufficientHay {}
        precondition(capacity.hunger == expectedAtExpiry.hunger && capacity.inventory == expectedAtExpiry.inventory)
        do {
            _ = try capacity.apply(.storeHayRequested, id: UUID(), at: expiry)
            preconditionFailure("spoiled pending batch stored")
        } catch OSOCareError.spoiledHay {}
        try check(capacity.apply(.discardSpoiledHayRequested, id: UUID(), at: expiry), "discard spoiled hay")
        precondition(capacity.inventory.hayQuantity == 0 && capacity.farm.phase == .empty)
        var mixed = OSOHayInventory(quantity: 2, completedAt: start)
        _ = mixed.add(1, completedAt: start.addingTimeInterval(3600))
        precondition(mixed.edibleQuantity(at: expiry) == 1 && mixed.spoiledQuantity(at: expiry) == 2)
        precondition(mixed.consume(at: expiry))
        precondition(mixed.hayQuantity == 2 && mixed.edibleQuantity(at: expiry) == 0)
        mixed.discardSpoiled(at: expiry)
        precondition(mixed.hayQuantity == 0)
        var latePickup = OSOAlpacaState()
        latePickup.farm = .init(phase: .drying, grassQuantity: 2,
                               startedAt: start.addingTimeInterval(-3600), finishesAt: start)
        try check(latePickup.apply(.storeHayRequested, id: UUID(), at: expiry.addingTimeInterval(-1)), "late pickup")
        precondition(latePickup.inventory.edibleQuantity(at: expiry) == 0)
        var unattendedDrying = OSOAlpacaState()
        unattendedDrying.farm = .init(phase: .drying, grassQuantity: 2, startedAt: start,
                                     finishesAt: start.addingTimeInterval(3600))
        unattendedDrying.refresh(at: start.addingTimeInterval(10800))
        precondition(unattendedDrying.farm.hayIsSpoiled(at: start.addingTimeInterval(10800)))
        var nearFull = OSOAlpacaState()
        nearFull.inventory = .init(quantity: 1, completedAt: start)
        nearFull.hunger = .init(value: 5, lastUpdatedAt: start)
        try check(nearFull.apply(.feedHayRequested, id: UUID(), at: start), "nutrition caps at full")
        precondition(nearFull.hunger.value == 0)
        let legacy = try JSONDecoder().decode(OSOHayInventory.self, from: Data("{\"hayQuantity\":37}".utf8))
        precondition(legacy.hayQuantity == 6 && legacy.edibleQuantity(at: start) == 0)
        var expiryRelaunch = OSOAlpacaState()
        expiryRelaunch.inventory = .init(quantity: 3, completedAt: start)
        let relaunchedHay = try JSONDecoder().decode(OSOAlpacaState.self, from: JSONEncoder().encode(expiryRelaunch))
        precondition(relaunchedHay.inventory.spoiledQuantity(at: expiry) == 3)
        precondition(relaunchedHay.inventory.bales == expiryRelaunch.inventory.bales)
        print("PASS: 6-hour growth, 1-hour drying, six-bale capacity, partial storage, exact 2-hour expiry, disposal, relaunch and legacy decode")

        // Saving fails: neither quantities nor the idempotency key are published.
        let persistence = ScriptedCareRepository()
        let store = OSOAlpacaStateStore(repository: persistence)
        let beforeSave = store.state
        persistence.fails = true
        precondition(!store.send(.interactionRecorded(event), id: event.id, at: start))
        precondition(store.state == beforeSave)
        persistence.fails = false
        precondition(store.send(.interactionRecorded(event), id: event.id, at: start))
        precondition(store.state.totalInteractionDuration == 65)
        let writes = persistence.writes
        precondition(store.send(.interactionRecorded(event), id: event.id, at: start))
        precondition(persistence.writes == writes)
        let reloaded = OSOAlpacaStateStore(repository: persistence)
        precondition(reloaded.state.processedEventIDs.contains(event.id))

        // NFC uses the previous wire format, and reacts only in an active attached session.
        precondition(OSOSnackPacket.decode(Data("01:H:00000001".utf8)) == .carrot(sequence: 1))
        precondition(OSOSnackPacket.decode(Data("01:C:00000001".utf8)) == .carrot(sequence: 1))
        precondition(OSOSnackPacket.decode(Data("01:C:ffffffff".utf8)) == .carrot(sequence: UInt32.max))
        precondition(OSOSnackPacket.decode(Data("CARROT".utf8)) == .carrot(sequence: nil))
        for malformed in ["", "READY", "01:C:0000001", "01:C:0000000G", "02:C:00000001", "01:X:00000001", "01:C:00000001\n", "CARROT\0"] {
            precondition(OSOSnackPacket.decode(Data(malformed.utf8)) == nil)
        }
        var snackGate = OSOSnackEventGate()
        let packet = Data("01:H:00000001".utf8)
        let signal = snackGate.accept(packet, at: 10)!
        precondition(snackGate.accept(packet, at: 11) == nil)
        precondition(snackGate.accept(Data("CARROT".utf8), at: 12) != nil)
        precondition(snackGate.accept(Data("CARROT".utf8), at: 12.1) == nil)
        precondition(snackGate.accept(Data("CARROT".utf8), at: 13) != nil)
        snackGate.reset()
        precondition(snackGate.accept(packet, at: 14) != nil, "new BLE connection owns a fresh sequence space")
        let beforeCarrot = store.state
        let beforeReaction = store.careReactionID
        for flags in [(false, true, true), (true, false, true), (true, true, false)] {
            precondition(!OSOHardwareSnackReaction.receive(signal, attached: flags.0,
                            active: flags.1, connected: flags.2, store: store))
        }
        precondition(store.state == beforeCarrot && store.careReactionID == beforeReaction)
        precondition(OSOHardwareSnackReaction.receive(signal, attached: true, active: true, connected: true, store: store))
        precondition(store.careReactionID == beforeReaction + 1)
        precondition(store.state.inventory == beforeCarrot.inventory && store.state.farm == beforeCarrot.farm)
        precondition(store.state.hunger == beforeCarrot.hunger)
        precondition(OSOHardwareSnackReaction.receive(signal, attached: true, active: true, connected: true, store: store))
        precondition(store.careReactionID == beforeReaction + 1, "duplicate signal cannot restart happy reaction")
        print("PASS: NFC packet validation, per-connection deduplication, attached/active/READY gate, carrot reaction without nutrition changes")

        // Overlapping channels accumulate separately; stop commits the remainder once.
        let measurements = ScriptedCareRepository()
        let measuredStore = OSOAlpacaStateStore(repository: measurements)
        var elapsed: TimeInterval = 0
        let interaction = OSOInteractionService(store: measuredStore, uptime: { elapsed },
                                                 date: { start.addingTimeInterval(elapsed) })
        interaction.setSpeechActive(true)
        interaction.setPettingActive(true)
        elapsed = 10
        interaction.stop()
        precondition(measuredStore.state.totalInteractionDuration == 20)
        interaction.stop()
        precondition(measuredStore.state.totalInteractionDuration == 20)
        interaction.setSpeechActive(true)
        elapsed = 13
        measurements.fails = true
        interaction.stop()
        precondition(measuredStore.state.totalInteractionDuration == 20)
        measurements.fails = false
        interaction.flush()
        precondition(measuredStore.state.totalInteractionDuration == 23)
        interaction.flush()
        precondition(measuredStore.state.totalInteractionDuration == 23)

        // Actual SwiftData codec/transaction path, including processed IDs.
        let disk = try OSOCareRepository(inMemory: true)
        try disk.save(state)
        let persisted = try disk.load()
        precondition(persisted == state)
        let migrationDisk = try OSOCareRepository(inMemory: true)
        var oldState = OSOAlpacaState()
        oldState.schemaVersion = 1
        let migrationStart = Date.now
        oldState.farm = .init(phase: .growing, grassQuantity: 2, startedAt: migrationStart,
                             finishesAt: migrationStart.addingTimeInterval(300))
        try migrationDisk.save(oldState)
        let migratedStore = OSOAlpacaStateStore(repository: migrationDisk)
        precondition(migratedStore.state.schemaVersion == 2)
        precondition(migratedStore.state.farm.finishesAt == migrationStart.addingTimeInterval(21600))
        let migratedSnapshot = try migrationDisk.load()
        precondition(migratedSnapshot?.schemaVersion == 2)
        print("PASS: care lifecycle, time boundaries, carry-over, idempotency, persistence failure, overlapping input, SwiftData round trip")
    }

    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) throws {
        let result = try value()
        precondition(result, label)
    }
}
