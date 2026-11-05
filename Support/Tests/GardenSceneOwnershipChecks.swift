import Foundation
import RealityKit

@main struct GardenSceneOwnershipChecks {
    @MainActor static func main() {
        let cached = HomeGardenScene()
        let ground = Entity()
        ground.name = "ground"
        let character = Entity()
        character.name = "garden-caretaker"
        let bed = Entity()
        bed.name = "garden-bed-0-stage-1"
        bed.isEnabled = false
        cached.root.addChild(ground)
        cached.root.addChild(character)
        cached.root.addChild(bed)
        cached.fitCamera(to: CGSize(width: 402, height: 874))

        let oldRenderer = Entity()
        let newRenderer = Entity()
        var previous = cached.makePresentationCopy()
        oldRenderer.addChild(previous.root)
        oldRenderer.addChild(previous.camera)
        for index in 0..<30 {
            let next = previous.makePresentationCopy()
            precondition(next.root !== previous.root && next.root !== cached.root)
            precondition(next.camera !== previous.camera && next.camera !== cached.camera)
            precondition(next.root.findEntity(named: "ground") !== previous.root.findEntity(named: "ground"))
            precondition(next.root.findEntity(named: "garden-bed-0-stage-1")?.isEnabled == false)
            newRenderer.addChild(next.root)
            newRenderer.addChild(next.camera)
            // Disposing an outgoing renderer must not detach the incoming scene.
            previous.root.removeFromParent()
            previous.camera.removeFromParent()
            precondition(next.root.parent === newRenderer && next.camera.parent === newRenderer)
            precondition(next.root.findEntity(named: "garden-caretaker") != nil)
            next.fitCamera(to: index.isMultiple(of: 2)
                           ? CGSize(width: 874, height: 402) : CGSize(width: 402, height: 874))
            previous = next
        }
        precondition(ground.parent === cached.root && character.parent === cached.root)
        precondition(cached.root.parent == nil && cached.camera.parent == nil)
        print("PASS: 30 home returns keep independent scene/camera ownership and preserve assets and bed visibility")
    }
}
