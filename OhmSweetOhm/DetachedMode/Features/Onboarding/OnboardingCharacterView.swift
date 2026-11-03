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
                Image("YangpacaGreeting").resizable().scaledToFit()
                    .padding(.top, 180)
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
    private let distanceScale = SceneCameraStyle.distanceScale(from: 45)

    init(model: Entity) {
        collectRig(model)
        let bounds = model.visualBounds(relativeTo: nil)
        let scale: Float = 1.1 / max(bounds.extents.y, 0.001)
        model.scale *= scale
        model.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        actor.addChild(model)
        root.addChild(actor)
        camera.camera.fieldOfViewInDegrees = SceneCameraStyle.fieldOfView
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
        let intro = progress.step == .introduction
        let naming = progress.step == .naming
        let reacting = progress.step == .empathy && t > 1.4
        let feeding = progress.step == .memory && progress.hasFed
        var x: Float = 0
        var bounce: Float = 0
        var yaw: Float = 0
        var roll: Float = 0
        var approach: Float = 0
        if naming {
            let fraction = min(1, t / 2.6)
            approach = reduceMotion ? 1 : fraction * fraction * (3 - 2 * fraction)
        }
        if !reduceMotion {
            if intro {
                if t < 1.3 { x = 1.10 - 0.16 * sin(t * .pi / 1.3) }
                else if t < 2.5 { x = -1.10 + 0.16 * sin((t - 1.3) * .pi / 1.2) }
                else if t < 5 {
                    let p = (t - 2.5) / 2.5
                    x = -0.95 * (1 - p) + 0.25 * sin(p * 3 * .pi) * (1 - p)
                    bounce = 0.09 * abs(sin(t * 8))
                    roll = 0.06 * sin(t * 8)
                }
                yaw = t < 5 ? 0.25 * sin(t * 4) : 0.08 * sin(t)
            } else if reacting {
                bounce = 0.035 * abs(sin(t * 6))
                roll = 0.045 * sin(t * 3)
            } else if feeding {
                bounce = 0.025 * abs(sin(Float(progress.feedingElapsed) * 9))
            } else if naming && approach < 1 {
                bounce = 0.025 * abs(sin(t * 12))
            }
        }
        actor.position = [x, 0.16 * approach + bounce, (-0.25 + 2.5 * approach) * distanceScale]
        actor.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: roll, axis: [0, 0, 1])
        actor.scale = SIMD3(repeating: progress.step == .seed ? 0.65 : 1)
        for rig in rigs {
            var pose = rig.rest
            for (index, name) in rig.names.enumerated() where index < pose.count {
                var angle: Float = 0
                var axis = SIMD3<Float>(1, 0, 0)
                if !reduceMotion {
                    switch name.split(separator: "/").last {
                    case "arm_L":
                        angle = intro ? -1 + 0.3 * sin(t * 9) : (reacting ? -0.9 : -0.25)
                        axis = [0, 0, 1]
                    case "arm_R": angle = reacting ? -0.7 : (feeding ? -0.5 : 0)
                    case "foot_L": angle = (intro && t < 5) || (naming && approach < 1) ? 0.3 * sin(t * 10) : 0
                    case "foot_R": angle = (intro && t < 5) || (naming && approach < 1) ? -0.3 * sin(t * 10) : 0
                    case "head": angle = feeding ? 0.12 * sin(Float(progress.feedingElapsed) * 9) : 0
                    case "body": angle = progress.step == .seed ? 0.15 : 0
                    default: continue
                    }
                }
                pose[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: axis)
            }
            rig.model.jointTransforms = pose
        }
    }
}
