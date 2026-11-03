import Foundation
import RealityKit

@main struct HeldWateringCanChecks {
    @MainActor static func main() async throws {
        let resources = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appending(path: "OhmSweetOhm/Resources/Models")
        let prototype = try await Entity(contentsOf: resources.appending(path: "Yangpaka.usdz"))
        let character = Entity()
        let instance = prototype.clone(recursive: true)
        let bounds = instance.visualBounds(relativeTo: nil)
        let scale: Float = 0.70 / max(bounds.extents.x, bounds.extents.z)
        instance.scale *= scale
        instance.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        character.addChild(instance)
        let model = try await Entity(contentsOf: resources.appending(path: "Garden/GardenWateringCan.usdz"))
        let root = Entity()
        root.addChild(character)
        let can = HeldWateringCan(character: character, model: model)
        let node = character.findEntity(named: "garden-watering-can")!
        precondition(!node.isEnabled && prototype.findEntity(named: "garden-watering-can") == nil)
        func rig(in entity: Entity) -> ModelEntity? {
            if let model = entity as? ModelEntity, model.jointNames.contains(where: { $0.hasSuffix("/arm_R") }) { return model }
            return entity.children.compactMap { rig(in: $0) }.first
        }
        let skeleton = rig(in: character)!
        can.update(pour: 0, visible: true)
        let first = node.position
        let nozzle = can.spoutPosition(relativeTo: root)
        var pose = skeleton.jointTransforms
        let index = skeleton.jointNames.firstIndex(where: { $0.hasSuffix("/arm_R") })!
        pose[index].rotation *= simd_quatf(angle: 0.75, axis: [1, 0, 0])
        skeleton.jointTransforms = pose
        can.update(pour: 1, visible: true)
        precondition(simd_distance(node.position, first) > 0.001, "The can must follow the animated hand")
        precondition(node.position.z > first.z, "The watering hand must lift forward, not behind the body")
        precondition(can.spoutPosition(relativeTo: character).z > node.position.z,
                     "The spout must stay in front of the hand")
        precondition(simd_distance(nozzle, can.spoutPosition(relativeTo: root)) > 0.001, "Water emission follows the tilted spout")
        precondition(can.spoutPosition(relativeTo: root).y < node.position(relativeTo: root).y,
                     "The nozzle must tip below the grip when pouring")
        let cloned = character.clone(recursive: true)
        let demoCan = HeldWateringCan(character: cloned)
        demoCan.update(pour: 1, visible: true)
        precondition(cloned.findEntity(named: "watering-can-nozzle") != nil, "Onboarding must reuse the attached prop without a second asset load")
        can.hide()
        precondition(!node.isEnabled && cloned.findEntity(named: "garden-watering-can")!.isEnabled,
                     "Hiding the home prop must not hide the independent onboarding clone")
        print("PASS: watering can follows the hand, emits from its spout and remains independent in onboarding")
    }
}
