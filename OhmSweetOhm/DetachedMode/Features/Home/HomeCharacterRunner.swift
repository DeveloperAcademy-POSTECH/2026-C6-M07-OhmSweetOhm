import RealityKit
import SwiftUI

/// A fixed-camera, playful two-foot run using the USDZ's original skeleton.
@MainActor
final class HomeCharacterRunner {
    let root = Entity()
    let camera = PerspectiveCamera()

    private let movingCharacter = Entity()
    private var rigs: [Rig] = []
    private var subscription: EventSubscription?
    private var elapsed: Double = 0
    private var animationEnabled = false
    private var sceneActive = false
    private var feedingElapsed: Double?
    private var lastFeedingTrigger = 0

    private struct Rig {
        let model: ModelEntity
        let restPose: [Transform]
        let names: [String]
    }

    init(model: Entity, runsInCircle: Bool = true) {
        // Normalize the imported model so the camera/path don't depend on USD units.
        let bounds = model.visualBounds(relativeTo: nil)
        let scale: Float = 1.1 / max(bounds.extents.y, 0.001)
        model.scale *= scale
        model.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        movingCharacter.addChild(model)
        root.addChild(movingCharacter)
        collectRigs(in: model)

        let fieldOfView = runsInCircle ? SceneCameraStyle.fieldOfView : SceneCameraStyle.characterFieldOfView
        camera.camera.fieldOfViewInDegrees = fieldOfView
        camera.camera.near = 0.01
        camera.camera.far = 100
        let target = SIMD3<Float>(0, 0.55, 0)
        // A gentle downward view and longer lens keep the head/body proportions natural.
        let previousPosition = runsInCircle ? SIMD3<Float>(0, 2.7, 4.8) : SIMD3<Float>(0, 0.75, 1.65)
        let position = target + (previousPosition - target) * SceneCameraStyle.distanceScale(from: 48, to: fieldOfView)
        camera.look(at: target, from: position, relativeTo: nil)
    }

    func start(in content: RealityViewCameraContent) {
        subscription?.cancel()
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.advance(by: event.deltaTime)
        }
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
    }

    func setSceneActive(_ active: Bool) {
        sceneActive = active
        if !active {
            feedingElapsed = nil
            resetPose()
        }
    }

    func reactToFeeding(trigger: Int, reduceMotion: Bool) {
        guard sceneActive, trigger > lastFeedingTrigger else { return }
        lastFeedingTrigger = trigger
        guard sceneActive, !reduceMotion else { return }
        feedingElapsed = 0
        resetPose()
    }

    private func resetPose() {
        movingCharacter.transform = .identity
        for rig in rigs { rig.model.jointTransforms = rig.restPose }
    }

    func setAnimationEnabled(_ enabled: Bool) {
        guard enabled != animationEnabled else { return }
        animationEnabled = enabled
        if !enabled {
            resetPose()
        }
    }

    private func collectRigs(in entity: Entity) {
        if let model = entity as? ModelEntity, !model.jointTransforms.isEmpty {
            rigs.append(Rig(model: model, restPose: model.jointTransforms, names: model.jointNames))
        }
        for child in entity.children { collectRigs(in: child) }
    }

    private func advance(by deltaTime: TimeInterval) {
        guard sceneActive else { return }
        if let feedingElapsed {
            advanceFeeding(from: feedingElapsed, by: deltaTime)
            return
        }
        guard animationEnabled else { return }
        // Ignore long background/rendering stalls instead of jumping around the path.
        elapsed += min(deltaTime, 1.0 / 15.0)
        let lap = Float(elapsed * 2 * .pi / 7.5)
        let stride = Float(elapsed * 2 * .pi * 1.65)
        let swing = sin(stride)
        let bounce = abs(swing)

        movingCharacter.position = [1.05 * sin(lap), 0.12 * bounce, 1.05 * cos(lap)]
        let heading = simd_quatf(angle: lap + .pi / 2, axis: [0, 1, 0])
        let forwardLean = simd_quatf(angle: 0.10, axis: [1, 0, 0])
        let wobble = simd_quatf(angle: 0.065 * swing, axis: [0, 0, 1])
        movingCharacter.orientation = heading * forwardLean * wobble
        movingCharacter.scale = [1, 0.98 + 0.04 * bounce, 1]

        for rig in rigs {
            var pose = rig.restPose
            for (index, name) in rig.names.enumerated() where index < pose.count {
                let joint = name.split(separator: "/").last.map(String.init) ?? name
                let angle: Float
                switch joint {
                case "foot_L": angle = 0.7 * swing
                case "foot_R": angle = -0.7 * swing
                case "arm_L": angle = -0.45 * swing
                case "arm_R": angle = 0.45 * swing
                case "ear_L", "ear_R": angle = 0.12 * sin(stride * 2 - 0.5)
                default: continue
                }
                pose[index].rotation = rig.restPose[index].rotation * simd_quatf(angle: angle, axis: [1, 0, 0])
            }
            rig.model.jointTransforms = pose
        }
    }

    private func advanceFeeding(from elapsed: Double, by deltaTime: TimeInterval) {
        let time = elapsed + min(deltaTime, 1.0 / 15.0)
        guard time < 1.4 else {
            feedingElapsed = nil
            resetPose()
            return
        }
        feedingElapsed = time
        let chew = sin(Float(time) * .pi * 6)
        movingCharacter.position.y = 0.025 * abs(chew)
        movingCharacter.scale = [1, 1 + 0.02 * abs(chew), 1]
        for rig in rigs {
            var pose = rig.restPose
            for (index, name) in rig.names.enumerated() where index < pose.count {
                let joint = name.split(separator: "/").last
                let angle: Float
                switch joint {
                case "head": angle = 0.13 * chew
                case "arm_L", "arm_R": angle = -0.2 + 0.06 * chew
                default: continue
                }
                pose[index].rotation = rig.restPose[index].rotation * simd_quatf(angle: angle, axis: [1, 0, 0])
            }
            rig.model.jointTransforms = pose
        }
    }
}
