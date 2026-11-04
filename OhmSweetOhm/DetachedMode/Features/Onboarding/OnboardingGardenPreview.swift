import RealityKit
import SwiftUI

struct OnboardingGardenPreview: View {
    let elapsed: TimeInterval
    @EnvironmentObject private var garden: HomeGardenStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene: DemonstrationGarden?

    var body: some View {
        GeometryReader { geometry in
            if let scene {
                RealityView { content in
                    content.camera = .virtual
                    content.add(scene.root)
                    content.add(scene.camera)
                    scene.present(at: elapsed, size: geometry.size, reduceMotion: reduceMotion)
                } update: { _ in
                    scene.present(at: elapsed, size: geometry.size, reduceMotion: reduceMotion)
                }
                .realityViewCameraControls(.none)
            } else {
                Image("HomeGarden").resizable().scaledToFit()
            }
        }
        .task {
            if let source = garden.scene { scene = DemonstrationGarden(root: source.makeOnboardingPreview()) }
        }
        .accessibilityLabel("이야기 씨앗이 새싹을 거쳐 간식으로 자라는 정원")
    }
}

@MainActor
private final class DemonstrationGarden {
    let root: Entity
    let camera = PerspectiveCamera()
    private var rigs: [(model: ModelEntity, rest: [Transform], names: [String])] = []
    private var drops: [ModelEntity] = []
    private var wateringCan: HeldWateringCan?

    init(root: Entity) {
        self.root = root
        camera.camera.fieldOfViewInDegrees = SceneCameraStyle.fieldOfView
        camera.camera.far = 100
        if let character = root.findEntity(named: "garden-caretaker") {
            collectRigs(character)
            wateringCan = HeldWateringCan(character: character)
        }
        for _ in 0..<5 {
            let drop = ModelEntity(mesh: .generateSphere(radius: 0.025),
                                   materials: [SimpleMaterial(color: .cyan, isMetallic: false)])
            drop.isEnabled = false
            root.addChild(drop)
            drops.append(drop)
        }
    }

    private func collectRigs(_ entity: Entity) {
        if let model = entity as? ModelEntity, !model.jointTransforms.isEmpty {
            rigs.append((model, model.jointTransforms, model.jointNames))
        }
        for child in entity.children { collectRigs(child) }
    }

    func present(at elapsed: TimeInterval, size: CGSize, reduceMotion: Bool) {
        let stage = elapsed < (reduceMotion ? 0.7 : 4.5) ? 0 : (elapsed < (reduceMotion ? 1.4 : 5.8) ? 1 : 2)
        for i in 0..<3 { root.findEntity(named: "garden-bed-1-stage-\(i)")?.isEnabled = i == stage }
        let walk = Float(min(1, max(0, (elapsed - 3.1) / 1.4)))
        let tending = elapsed >= 4.5 && elapsed < 6.2
        if let character = root.findEntity(named: "garden-caretaker"), !reduceMotion {
            character.position = [-0.36 * walk, 0.28 + (walk < 1 ? 0.025 * abs(sin(Float(elapsed) * 9)) : 0), 0.64]
            character.orientation = simd_quatf(angle: -.pi / 2 * walk, axis: [0, 1, 0])
        }
        for rig in rigs {
            var pose = rig.rest
            for (i, name) in rig.names.enumerated() where i < pose.count {
                let joint = name.split(separator: "/").last
                var angle: Float = 0
                if !reduceMotion {
                    switch joint {
                    case "foot_L": angle = walk < 1 ? 0.3 * sin(Float(elapsed) * 9) : 0
                    case "foot_R": angle = walk < 1 ? -0.3 * sin(Float(elapsed) * 9) : 0
                    case "arm_R": angle = tending ? 0.75 : 0
                    case "body", "head": angle = tending ? 0.15 : 0
                    default: continue
                    }
                }
                pose[i].rotation = rig.rest[i].rotation * simd_quatf(angle: angle, axis: [1, 0, 0])
            }
            rig.model.jointTransforms = pose
        }
        let pouring = Float(min(1, max(0, (elapsed - 4.5) / 0.35)))
        wateringCan?.update(pour: pouring, visible: tending && !reduceMotion)
        let start = wateringCan?.spoutPosition(relativeTo: root) ?? SIMD3<Float>(-0.36, 0.7, 0.64)
        for (i, drop) in drops.enumerated() {
            drop.isEnabled = tending && !reduceMotion
            let phase = (Float(elapsed) * 1.4 + Float(i) / 5).truncatingRemainder(dividingBy: 1)
            drop.position = start + (SIMD3<Float>(-1.04, 0.40, 0.60) - start) * phase
                + SIMD3<Float>(0, 0.08 * sin(phase * .pi), 0)
        }
        let aspect = Float(max(1, size.width) / max(1, size.height))
        let distance = max(13, 3.6 / (tan(SceneCameraStyle.fieldOfView * .pi / 360) * aspect))
        let target = SIMD3<Float>(0, 0.4, 0)
        camera.look(at: target, from: target + simd_normalize(SIMD3<Float>(3.6, 7.6, 10)) * distance, relativeTo: nil)
    }
}
