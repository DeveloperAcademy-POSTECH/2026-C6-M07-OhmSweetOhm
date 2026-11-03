import RealityKit
import SwiftUI

struct OnboardingCharacterView: View {
    let progress: OnboardingProgress
    var approachElapsed: TimeInterval? = nil
    var onReady: (() -> Void)? = nil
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
                    scene.present(progress, approachElapsed: approachElapsed, reduceMotion: reduceMotion)
                } update: { _ in scene.present(progress, approachElapsed: approachElapsed, reduceMotion: reduceMotion) }
                .realityViewCameraControls(.none)
                .accessibilityLabel("인사하고 이야기를 듣는 양파카")
            } else if failed {
                GeometryReader { geometry in
                    Image("OnboardingCharacter").resizable().scaledToFit()
                        .frame(width: geometry.size.width * 1.15)
                        .scaleEffect(1 + 1.5 * (approachElapsed.map { OnboardingApproach.fraction(at: $0, reduceMotion: reduceMotion) } ?? 0), anchor: .center)
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.65)
                }
                    .accessibilityLabel("인사하는 양파카")
            } else { Color.clear }
        }
        .task {
            do { scene = OnboardingCharacterScene(model: try await characterAssets.makeInstance()) }
            catch { failed = true }
            guard !Task.isCancelled else { return }
            onReady?()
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

    func present(_ progress: OnboardingProgress, approachElapsed: TimeInterval?, reduceMotion: Bool) {
        let t = Float(approachElapsed ?? progress.elapsed)
        let approach = approachElapsed.map { Float(OnboardingApproach.fraction(at: $0, reduceMotion: reduceMotion)) } ?? 0
        let isWalking = approach > 0 && approach < 1
        // Stay centered and keep waving when the first-meeting text appears.
        let sway: Float = reduceMotion ? 0 : 0.018 * sin(t * 2)
        let bounce: Float = !reduceMotion && isWalking ? 0.025 * abs(sin(t * 12)) : 0
        actor.position = [0, 0.16 * approach + bounce, (-0.25 + 2.5 * approach) * distanceScale]
        actor.orientation = simd_quatf(angle: sway, axis: [0, 0, 1])
        for rig in rigs {
            var pose = rig.rest
            for (index, name) in rig.names.enumerated() where index < pose.count {
                var angle: Float = 0
                var axis = SIMD3<Float>(1, 0, 0)
                switch name.split(separator: "/").last {
                case "arm_L":
                    let wave: Float = reduceMotion ? -1.7 : -1.7 + 0.25 * sin(t * 7)
                    angle = wave * (1 - approach)
                    axis = [0, 0, 1]
                case "foot_L": angle = isWalking && !reduceMotion ? 0.3 * sin(t * 10) : 0
                case "foot_R": angle = isWalking && !reduceMotion ? -0.3 * sin(t * 10) : 0
                default: continue
                }
                pose[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: axis)
            }
            rig.model.jointTransforms = pose
        }
    }
}
