import RealityKit
import SwiftUI

struct OnboardingCharacterView: View {
    var hasContinued: Bool
    var onStageChanged: (OnboardingStage) -> Void
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene: OnboardingCharacterScene?
    @State private var failedToLoad = false
    @State private var isVisible = false

    var body: some View {
        Group {
            if let scene {
                RealityView { content in
                    content.camera = .virtual
                    content.add(scene.root)
                    content.add(scene.camera)
                    scene.start(in: content)
                } update: { _ in
                    scene.isActive = isVisible && scenePhase == .active
                    scene.hasContinued = hasContinued
                }
                .realityViewCameraControls(.none)
                .accessibilityLabel("손을 흔들며 다가오는 양파카")
            } else if failedToLoad {
                ContentUnavailableView {
                    Label("양파카를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("다시 시도") { Task { await prepareCharacter() } }
                    Button("이름 짓기 계속하기") { onStageChanged(.naming) }
                }
            } else {
                Color.clear
            }
        }
        .task { await prepareCharacter() }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            scene?.isActive = false
        }
    }

    private func prepareCharacter() async {
        guard scene == nil else { return }
        failedToLoad = false
        do {
            let model = try await characterAssets.makeInstance()
            let prepared = OnboardingCharacterScene(model: model, reduceMotion: reduceMotion,
                                                              onStageChanged: onStageChanged)
            guard !Task.isCancelled else { return }
            scene = prepared
        } catch {
            guard !Task.isCancelled else { return }
            failedToLoad = true
        }
    }
}

@MainActor
private final class OnboardingCharacterScene {
    let root = Entity()
    let camera = PerspectiveCamera()
    var isActive = false
    var hasContinued = false

    private let actor = Entity()
    private var rigs: [(model: ModelEntity, rest: [Transform], names: [String])] = []
    private var subscription: EventSubscription?
    private var elapsed: TimeInterval = 0
    private var greetingElapsed: TimeInterval = 0
    private var stage = OnboardingStage.arrival
    private let reduceMotion: Bool
    private let onStageChanged: (OnboardingStage) -> Void
    private let cameraDistanceScale = SceneCameraStyle.distanceScale(from: 45)

    init(model: Entity, reduceMotion: Bool, onStageChanged: @escaping (OnboardingStage) -> Void) {
        self.reduceMotion = reduceMotion
        self.onStageChanged = onStageChanged
        collectRig(in: model)
        let bounds = model.visualBounds(relativeTo: nil)
        let scale: Float = 1.1 / max(bounds.extents.y, 0.001)
        model.scale *= scale
        model.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        actor.addChild(model)
        root.addChild(actor)
        camera.camera.fieldOfViewInDegrees = SceneCameraStyle.fieldOfView
        camera.camera.near = 0.01
        camera.camera.far = 30
        camera.look(at: [0, 1.1, 0], from: [0, 1.1, 3.9 * cameraDistanceScale], relativeTo: nil)
        updatePose()
    }

    func start(in content: RealityViewCameraContent) {
        subscription?.cancel()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            guard let self, self.isActive, self.stage != .naming else { return }
            let delta = min(event.deltaTime, 1.0 / 15.0)
            self.greetingElapsed += delta
            self.elapsed = OnboardingSequence.advancedElapsed(self.elapsed, by: delta,
                                                              hasContinued: self.hasContinued,
                                                              reduceMotion: self.reduceMotion)
            self.updatePose()
            let next = OnboardingSequence.stage(at: self.elapsed, reduceMotion: self.reduceMotion)
            if next != self.stage {
                self.stage = next
                self.onStageChanged(next)
            }
        }
    }

    private func collectRig(in entity: Entity) {
        if let model = entity as? ModelEntity, !model.jointTransforms.isEmpty {
            rigs.append((model, model.jointTransforms, model.jointNames))
        }
        for child in entity.children { collectRig(in: child) }
    }

    private func updatePose() {
        let progress = OnboardingSequence.approachProgress(at: elapsed, reduceMotion: reduceMotion)
        let arriving = min(1, Float(elapsed / 0.65))
        let pop = reduceMotion ? 1 : 1 - pow(1 - arriving, 3)
        actor.scale = SIMD3(repeating: max(0.01, pop))
        let walking = !reduceMotion && elapsed >= 4.5 && elapsed < 7.1
        let stride = Float(elapsed * 12)
        actor.position = [0, 0.16 * progress + (walking ? 0.025 * abs(sin(stride)) : 0),
                          (-0.25 + 2.5 * progress) * cameraDistanceScale]
        actor.orientation = simd_quatf(angle: walking ? 0.025 * sin(stride) : 0, axis: [0, 0, 1])
        for rig in rigs {
            var pose = rig.rest
            for (index, name) in rig.names.enumerated() where index < pose.count {
                let joint = name.split(separator: "/").last
                var angle: Float = 0
                var axis = SIMD3<Float>(1, 0, 0)
                if !reduceMotion {
                    switch joint {
                    case "arm_L":
                        angle = elapsed < 4.5 ? -1.0 + 0.3 * sin(Float(greetingElapsed * 9)) : -0.45
                        axis = [0, 0, 1]
                    case "arm_R": angle = walking ? -0.3 * sin(stride) : 0
                    case "foot_L": angle = walking ? 0.4 * sin(stride) : 0
                    case "foot_R": angle = walking ? -0.4 * sin(stride) : 0
                    default: continue
                    }
                }
                pose[index].rotation = rig.rest[index].rotation * simd_quatf(angle: angle, axis: axis)
            }
            rig.model.jointTransforms = pose
        }
    }
}
