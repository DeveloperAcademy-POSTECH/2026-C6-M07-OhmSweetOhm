import RealityKit
import SwiftUI

struct OnboardingCharacterView: View {
    let progress: OnboardingProgress
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene: OnboardingCharacterScene?
    @State private var failed = false

    var body: some View {
        Group {
            if let scene {
                RealityView { content in
                    content.camera = .virtual
                    content.add(scene.root)
                    content.add(scene.camera)
                    scene.present(progress, reduceMotion: reduceMotion)
                } update: { _ in scene.present(progress, reduceMotion: reduceMotion) }
                .realityViewCameraControls(.none)
                .accessibilityLabel("인사하고 이야기를 듣는 양파카")
            } else if failed {
                GeometryReader { geometry in
                    Image("OnboardingCharacter").resizable().scaledToFit()
                        .frame(width: geometry.size.width * 1.15)
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.65)
                }
                    .accessibilityLabel("인사하는 양파카")
            } else { Color.clear }
        }
        .task {
            do { scene = OnboardingCharacterScene(model: try await characterAssets.makeInstance()) }
            catch { failed = true }
        }
    }
}

@MainActor
private final class OnboardingCharacterScene {
    let root = Entity()
    let camera = PerspectiveCamera()
    private let actor = Entity()
    private var rigs: [(model: ModelEntity, rest: [Transform], names: [String])] = []
    private let distanceScale = SceneCameraStyle.distanceScale(from: 45, to: SceneCameraStyle.characterFieldOfView)

    init(model: Entity) {
        collectRig(model)
        let bounds = model.visualBounds(relativeTo: nil)
        let scale: Float = 1.1 / max(bounds.extents.y, 0.001)
        model.scale *= scale
        model.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        actor.addChild(model)
        root.addChild(actor)
        camera.camera.fieldOfViewInDegrees = SceneCameraStyle.characterFieldOfView
        camera.camera.near = 0.01
        camera.camera.far = 40
        camera.look(at: [0, 1.1, 0], from: [0, 1.1, 3.9 * distanceScale], relativeTo: nil)
    }

    private func collectRig(_ entity: Entity) {
        if let model = entity as? ModelEntity, !model.jointTransforms.isEmpty {
            rigs.append((model, model.jointTransforms, model.jointNames))
        }
        for child in entity.children { collectRig(child) }
    }

    func present(_ progress: OnboardingProgress, reduceMotion: Bool) {
        let t = Float(progress.elapsed)
        // Stay centered and keep waving when the first-meeting text appears.
        let sway: Float = reduceMotion ? 0 : 0.018 * sin(t * 2)
        actor.position = [0, 0, -0.25 * distanceScale]
        actor.orientation = simd_quatf(angle: sway, axis: [0, 0, 1])
        for rig in rigs {
            var pose = rig.rest
            for (index, name) in rig.names.enumerated() where index < pose.count {
                guard name.split(separator: "/").last == "arm_L" else { continue }
                let angle: Float = reduceMotion ? -1.7 : -1.7 + 0.25 * sin(t * 7)
                pose[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: [0, 0, 1])
            }
            rig.model.jointTransforms = pose
        }
    }
}
