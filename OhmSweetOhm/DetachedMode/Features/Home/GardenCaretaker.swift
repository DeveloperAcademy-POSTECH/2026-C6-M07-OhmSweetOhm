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
    private let groundY: Float
    private var beds: [Bed]
    private let obstacles: [GardenWalkingPath.Obstacle]
    private var rigs: [(model: ModelEntity, rest: [Transform], names: [String])] = []
    private var path: [SIMD2<Float>] = []
    private var targetBed: Int?
    private var pendingBeds: [Int] = []
    private var tendingTime: Float?
    private var time: Float = 0
    private var drops: [ModelEntity] = []
    private var subscription: EventSubscription?
    var isActive = false
    var reduceMotion = false

    init(character: Entity, groundY: Float, beds: [Bed], obstacles: [GardenWalkingPath.Obstacle], root: Entity) {
        self.character = character
        self.groundY = groundY
        self.beds = beds
        self.obstacles = obstacles
        collectRigs(character)
        let material = SimpleMaterial(color: .init(red: 0.35, green: 0.73, blue: 0.98, alpha: 1), isMetallic: false)
        for _ in 0..<8 {
            let drop = ModelEntity(mesh: .generateSphere(radius: 0.022), materials: [material])
            drop.isEnabled = false
            root.addChild(drop)
            drops.append(drop)
        }
        for bed in beds {
            for (index, stage) in bed.stages.enumerated() { stage.isEnabled = index == bed.growth }
        }
    }

    func start(in content: RealityViewCameraContent) {
        subscription?.cancel()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.advance(Float(min(event.deltaTime, 1.0 / 20)))
        }
    }

    func setActive(_ active: Bool, reduceMotion: Bool) {
        isActive = active
        self.reduceMotion = reduceMotion
        if !active || reduceMotion {
            character.position.y = groundY
            for rig in rigs { rig.model.jointTransforms = rig.rest }
            for drop in drops { drop.isEnabled = false }
        }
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
            if let route = GardenWalkingPath.routeToBed(from: from, bed: bed, obstacles: obstacles) {
                targetBed = index
                path = route
                return
            }
        }
    }

    private func advance(_ delta: Float) {
        guard isActive, !reduceMotion else { return }
        time += delta
        if let current = tendingTime, let index = targetBed {
            tend(index, elapsed: current + delta)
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
        for (i, drop) in drops.enumerated() {
            let phase = (elapsed * 1.5 + Float(i) / Float(drops.count)).truncatingRemainder(dividingBy: 1)
            let point = position + (target - position) * phase
            drop.position = [point.x + 0.04 * sin(Float(i) * 7),
                             groundY + 0.36 * (1 - phase) + 0.18 * sin(phase * .pi), point.y]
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
            pose(walking: false, tending: 0)
            tendingTime = nil
            targetBed = nil
        }
    }

    private func pose(walking: Bool, tending: Float) {
        for rig in rigs {
            var transforms = rig.rest
            for (index, name) in rig.names.enumerated() where index < transforms.count {
                let joint = name.split(separator: "/").last
                var angle: Float = 0
                var axis = SIMD3<Float>(1, 0, 0)
                switch joint {
                case "foot_L": angle = walking ? 0.36 * sin(time * 9) : 0
                case "foot_R": angle = walking ? -0.36 * sin(time * 9) : 0
                case "arm_L": angle = walking ? -0.28 * sin(time * 9) : -0.65 * tending
                case "arm_R": angle = walking ? 0.28 * sin(time * 9) : -0.75 * tending + 0.12 * sin(time * 7) * tending
                case "body": angle = 0.18 * tending
                case "head": angle = 0.12 * tending
                case "ear_L", "ear_R": angle = 0.04 * sin(time * 3); axis = [0, 0, 1]
                default: continue
                }
                transforms[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: axis)
            }
            rig.model.jointTransforms = transforms
        }
    }
}
