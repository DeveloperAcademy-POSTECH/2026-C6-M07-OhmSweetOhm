import RealityKit
import SwiftUI

/// Decorative, session-local gardening. It does not create or consume snack records.
@MainActor
final class GardenCaretaker {
    struct Bed {
        let position: SIMD2<Float>
        let stages: [Entity]
        var growth: Int = 0
    }
    private let character: Entity
    private let root: Entity
    private let wateringCan: HeldWateringCan
    private let groundY: Float
    private var beds: [Bed]
    private let obstacles: [GardenWalkingPath.Obstacle]
    private let navigator: GardenWalkingPath.Navigator
    private var rigs: [(model: ModelEntity, rest: [Transform], names: [String])] = []
    private var path: [SIMD2<Float>] = []
    private var targetBed: Int?
    private var pendingBeds: [Int] = []
    private var tendingTime: Float?
    private var time: Float = 0
    private var nextNeckStretch: Float = .random(in: 12...18)
    private var neckStretchTime: Float?
    private var drops: [ModelEntity] = []
    private var subscription: EventSubscription?
    private var animationBudget = GardenAnimationBudget()
    private var onArrivalAtBambooGrove: (() -> Void)?
    var isActive = false
    var reduceMotion = false

    init(character: Entity, groundY: Float, beds: [Bed], obstacles: [GardenWalkingPath.Obstacle], root: Entity,
         wateringCanModel: Entity? = nil) {
        self.character = character
        self.root = root
        wateringCan = HeldWateringCan(character: character, model: wateringCanModel)
        self.groundY = groundY
        self.beds = beds
        self.obstacles = obstacles
        navigator = GardenWalkingPath.Navigator(obstacles: obstacles)
        collectRigs(character)
        let material = SimpleMaterial(color: .init(red: 0.35, green: 0.73, blue: 0.98, alpha: 1), isMetallic: false)
        for _ in 0..<8 {
            let drop = ModelEntity(mesh: .generateSphere(radius: 0.022), materials: [material])
            drop.name = "garden-caretaker-drop"
            drop.isEnabled = false
            root.addChild(drop)
            drops.append(drop)
        }
        for bed in beds {
            for (index, stage) in bed.stages.enumerated() { stage.isEnabled = index == bed.growth }
        }
    }

    func makePresentationCopy(character: Entity, root: Entity) -> GardenCaretaker {
        // Generated droplets are owned by the new animator, not copied twice.
        for child in Array(root.children) where child.name == "garden-caretaker-drop" {
            child.removeFromParent()
        }
        let copiedBeds = beds.map { bed in
            Bed(position: bed.position,
                stages: bed.stages.compactMap { root.findEntity(named: $0.name) },
                growth: bed.growth)
        }
        return GardenCaretaker(character: character, groundY: groundY, beds: copiedBeds,
                               obstacles: obstacles, root: root)
    }

    func start(in content: RealityViewCameraContent) {
        subscription?.cancel()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            guard let self, self.isActive, !self.reduceMotion else { return }
            let process = ProcessInfo.processInfo
            if let step = self.animationBudget.consume(delta: Float(event.deltaTime),
                                                       thermal: process.thermalState,
                                                       lowPower: process.isLowPowerModeEnabled) {
                self.advance(step)
            }
        }
    }

    func setActive(_ active: Bool, reduceMotion: Bool) {
        guard isActive != active || self.reduceMotion != reduceMotion else { return }
        isActive = active
        self.reduceMotion = reduceMotion
        if !active || reduceMotion {
            cancelBambooGroveWalk()
            animationBudget.reset()
            neckStretchTime = nil
            nextNeckStretch = time + .random(in: 18...28)
            character.position.y = groundY
            for rig in rigs { rig.model.jointTransforms = rig.rest }
            for drop in drops { drop.isEnabled = false }
            wateringCan.hide()
        }
    }

    @discardableResult
    func walkToBambooGrove(onArrival: @escaping () -> Void) -> Bool {
        guard isActive, !reduceMotion, onArrivalAtBambooGrove == nil else { return false }
        let from = SIMD2(character.position.x, character.position.z)
        guard let route = navigator.route(from: from, to: HomeGardenScene.bambooGroveEntrance) else { return false }
        tendingTime = nil
        targetBed = nil
        neckStretchTime = nil
        wateringCan.hide()
        for drop in drops { drop.isEnabled = false }
        path = route
        onArrivalAtBambooGrove = onArrival
        return true
    }

    private func cancelBambooGroveWalk() {
        guard onArrivalAtBambooGrove != nil else { return }
        onArrivalAtBambooGrove = nil
        path = []
        nextNeckStretch = time + .random(in: 18...28)
    }

    private func collectRigs(_ entity: Entity) {
        if let model = entity as? ModelEntity, !model.jointTransforms.isEmpty {
            rigs.append((model, model.jointTransforms, model.jointNames))
        }
        for child in entity.children { collectRigs(child) }
    }

    private func chooseDestination() {
        if pendingBeds.isEmpty { pendingBeds = beds.indices.shuffled() }
        let from = SIMD2(character.position.x, character.position.z)
        while let index = pendingBeds.popLast() {
            let bed = beds[index].position
            if let route = navigator.routeToBed(from: from, bed: bed) {
                targetBed = index
                path = route
                return
            }
        }
    }

    func advance(_ delta: Float) {
        guard isActive, !reduceMotion else { return }
        time += delta
        if onArrivalAtBambooGrove != nil {
            advanceBambooGroveWalk(delta)
            return
        }
        if let current = tendingTime, let index = targetBed {
            tend(index, elapsed: current + delta)
            return
        }
        if let elapsed = neckStretchTime {
            stretchNeck(elapsed: elapsed + delta)
            return
        }
        if time >= nextNeckStretch {
            neckStretchTime = 0
            stretchNeck(elapsed: 0)
            return
        }
        if targetBed == nil { chooseDestination() }
        guard let waypoint = path.first else {
            if targetBed != nil { tendingTime = 0 }
            return
        }
        let position = SIMD2(character.position.x, character.position.z)
        let direction = waypoint - position
        let distance = simd_length(direction)
        if distance < 0.025 { path.removeFirst(); return }
        let velocity = direction / distance
        let moved = position + velocity * min(distance, delta * 0.43)
        character.position = [moved.x, groundY + abs(sin(time * 9)) * 0.025, moved.y]
        face(velocity, delta: delta)
        pose(walking: true, tending: 0)
        wateringCan.hide()
    }

    private func advanceBambooGroveWalk(_ delta: Float) {
        guard let waypoint = path.first else {
            let onArrival = onArrivalAtBambooGrove
            onArrivalAtBambooGrove = nil
            character.position.y = groundY
            pose(walking: false, tending: 0)
            nextNeckStretch = time + .random(in: 18...28)
            onArrival?()
            return
        }
        let position = SIMD2(character.position.x, character.position.z)
        let direction = waypoint - position
        let distance = simd_length(direction)
        if distance < 0.025 { path.removeFirst(); return }
        let velocity = direction / distance
        let moved = position + velocity * min(distance, delta * 0.60)
        let stride = time * 6.5
        character.position = [moved.x, groundY + abs(sin(stride)) * 0.035, moved.y]
        face(velocity, delta: delta)
        pose(walking: true, tending: 0, walkingPhase: stride)
    }

    private func face(_ direction: SIMD2<Float>, delta: Float) {
        let target = simd_quatf(angle: atan2(direction.x, direction.y), axis: [0, 1, 0])
        character.orientation = simd_slerp(character.orientation, target, min(1, delta * 8))
    }

    private func tend(_ index: Int, elapsed: Float) {
        let previous = tendingTime ?? 0
        tendingTime = elapsed
        let target = beds[index].position
        let position = SIMD2(character.position.x, character.position.z)
        face(target - position, delta: 0.05)
        character.position.y = groundY
        pose(walking: false, tending: sin(min(1, elapsed / 0.4) * .pi / 2))
        let pouring = min(1, max(0, (elapsed - 0.15) / 0.35)) * min(1, max(0, (2.8 - elapsed) / 0.5))
        wateringCan.update(pour: pouring, visible: true)
        let start = wateringCan.spoutPosition(relativeTo: root)
        let end = SIMD3<Float>(target.x, groundY + 0.12, target.y)
        for (i, drop) in drops.enumerated() {
            let phase = (elapsed * 1.5 + Float(i) / Float(drops.count)).truncatingRemainder(dividingBy: 1)
            drop.position = start + (end - start) * phase
                + SIMD3<Float>(0.018 * sin(Float(i) * 7) * phase, 0.10 * sin(phase * .pi), 0)
            drop.isEnabled = elapsed > 0.35 && elapsed < 2.3
        }
        if previous < 2.3, elapsed >= 2.3, beds[index].growth < beds[index].stages.count - 1 {
            let old = beds[index].growth
            beds[index].stages[old].isEnabled = false
            beds[index].growth += 1
            beds[index].stages[old + 1].isEnabled = true
        }
        if (tendingTime ?? elapsed) >= 3 {
            for drop in drops { drop.isEnabled = false }
            wateringCan.hide()
            pose(walking: false, tending: 0)
            tendingTime = nil
            targetBed = nil
        }
    }

    private func stretchNeck(elapsed: Float) {
        let duration: Float = 4.2
        wateringCan.hide()
        for drop in drops { drop.isEnabled = false }
        character.position.y = groundY
        guard elapsed < duration else {
            neckStretchTime = nil
            nextNeckStretch = time + .random(in: 18...28)
            pose(walking: false, tending: 0)
            return
        }
        neckStretchTime = elapsed
        // Rise onto the toes, strain twice, then let the effort go.
        let rise = min(1, elapsed / 1.0)
        let fall = min(1, max(0, (duration - elapsed) / 1.2))
        let easedRise = rise * rise * (3 - 2 * rise)
        let easedFall = fall * fall * (3 - 2 * fall)
        let effort = easedRise * easedFall
        let push = 0.82 + 0.18 * sin(max(0, elapsed - 1) * .pi * 2)
        let tremble = sin(elapsed * 38) * 0.025 * effort * effort
        pose(walking: false, tending: 0, neckStretch: max(0, effort * push + tremble))
    }

    private func pose(walking: Bool, tending: Float, neckStretch: Float = 0, walkingPhase: Float? = nil) {
        let stride = walkingPhase ?? time * 9
        for rig in rigs {
            var transforms = rig.rest
            for (index, name) in rig.names.enumerated() where index < transforms.count {
                let joint = name.split(separator: "/").last
                var angle: Float = 0
                var axis = SIMD3<Float>(1, 0, 0)
                switch joint {
                case "foot_L", "foot_R":
                    angle = walking ? (joint == "foot_L" ? 0.36 : -0.36) * sin(stride) : -0.24 * neckStretch
                    if neckStretch > 0 {
                        // Rotate around the toe, not the ankle: the heels lift while
                        // the front of each foot stays planted on the ground.
                        let toe = SIMD3<Float>(0, 0.06, 0.14)
                        let rotation = simd_quatf(angle: angle, axis: axis)
                        transforms[index].translation += rig.rest[index].rotation.act(toe - rotation.act(toe))
                        // Feet are children of the body; cancel its upward effort.
                        transforms[index].translation.y -= 0.055 * neckStretch
                    }
                case "arm_L":
                    angle = walking ? -0.28 * sin(stride) : 0.65 * tending
                    if neckStretch > 0 { angle = -0.22 * neckStretch; axis = [0, 0, 1] }
                case "arm_R":
                    angle = walking ? 0.28 * sin(stride) : 0.75 * tending + 0.12 * sin(time * 7) * tending
                    if neckStretch > 0 { angle = 0.22 * neckStretch; axis = [0, 0, 1] }
                case "body": angle = 0.18 * tending
                    transforms[index].translation += rig.rest[index].rotation.act([0, 0.055 * neckStretch, 0])
                case "head":
                    // Look upward with effort without pulling the head off the body.
                    angle = 0.12 * tending - 0.16 * neckStretch
                case "ear_L", "ear_R": angle = 0.04 * sin(time * 3); axis = [0, 0, 1]
                default: continue
                }
                transforms[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: axis)
            }
            rig.model.jointTransforms = transforms
        }
    }
}
