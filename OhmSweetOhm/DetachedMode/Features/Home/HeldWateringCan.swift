import RealityKit
import SwiftUI

/// Follows the skinned right-hand pose without modifying the cached character.
@MainActor
final class HeldWateringCan {
    private let character: Entity
    private let node: Entity
    private let nozzle: Entity
    private var rig: ModelEntity?
    private var jointChain: [Int] = []

    init(character: Entity, model: Entity? = nil) {
        self.character = character
        if let model {
            let bounds = model.visualBounds(relativeTo: nil)
            let scale: Float = 0.44 / max(bounds.extents.x, bounds.extents.z, 0.001)
            model.scale *= scale
            // Source model: handle at +X, spout at -X, Y up.
            // Place the handle around the palm and turn the spout toward +Z.
            let handle = SIMD3<Float>(0.65, 0.12, 0)
            model.position -= handle * scale
            let turn = Entity()
            turn.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
            turn.addChild(model)
            node = Entity()
            node.name = "garden-watering-can"
            node.addChild(turn)
            nozzle = Entity()
            nozzle.name = "watering-can-nozzle"
            nozzle.position = [-0.90, 0.53, 0]
            model.addChild(nozzle)
            character.addChild(node)
        } else {
            // Onboarding receives an independent clone with the prop attached.
            node = character.findEntity(named: "garden-watering-can") ?? Entity()
            nozzle = node.findEntity(named: "watering-can-nozzle") ?? node
        }
        findRig(character)
        if let rig, let index = rig.jointNames.firstIndex(where: { $0.hasSuffix("/arm_R") }) {
            let pieces = rig.jointNames[index].split(separator: "/")
            for count in 1...pieces.count {
                let name = pieces.prefix(count).joined(separator: "/")
                if let index = rig.jointNames.firstIndex(of: name) { jointChain.append(index) }
            }
        }
        hide()
    }

    private func findRig(_ entity: Entity) {
        if let model = entity as? ModelEntity, model.jointNames.contains(where: { $0.hasSuffix("/arm_R") }) {
            rig = model
            return
        }
        for child in entity.children where rig == nil { findRig(child) }
    }

    private func handTransform() -> Transform? {
        guard let rig, !jointChain.isEmpty else { return nil }
        let transforms = rig.jointTransforms
        var matrix = matrix_identity_float4x4
        for index in jointChain {
            guard index < transforms.count else { return nil }
            matrix *= transforms[index].matrix
        }
        // The arm has no separate hand bone: its local +Y endpoint is the palm.
        matrix *= Transform(translation: [0, 0.26, 0]).matrix
        return Transform(matrix: rig.transformMatrix(relativeTo: character) * matrix)
    }

    func update(pour: Float, visible: Bool) {
        guard visible, let hand = handTransform() else { hide(); return }
        node.isEnabled = true
        node.position = hand.translation
        // The imported arm's local axes differ from the character's forward +Z.
        // Follow the palm position, but pour in character space so skeletal
        // rotations cannot swing the spout backward through the body.
        node.orientation = simd_quatf(angle: 0.85 * min(1, max(0, pour)), axis: [1, 0, 0])
    }

    func spoutPosition(relativeTo root: Entity) -> SIMD3<Float> { nozzle.position(relativeTo: root) }
    func hide() {
        if node.isEnabled { node.isEnabled = false }
    }
}
