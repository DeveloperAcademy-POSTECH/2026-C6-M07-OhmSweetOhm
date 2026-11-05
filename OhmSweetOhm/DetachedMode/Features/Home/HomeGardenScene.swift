import Combine
import RealityKit
import SwiftUI

/// Owns the composed scene for this app run, including navigation away and back.
@MainActor
final class HomeGardenStore: ObservableObject {
    @Published private(set) var scene: HomeGardenScene?
    @Published private(set) var failed = false
    private var loading: Task<HomeGardenScene, Error>?
    private(set) var presentationScene: HomeGardenScene?

    func registerPresentation(_ scene: HomeGardenScene) {
        presentationScene = scene
    }

    func load(characterAssets: CharacterAssetStore) async {
        guard scene == nil else { return }
        if loading == nil {
            failed = false
            loading = Task {
                try await HomeGardenScene.make(character: characterAssets.makeInstance())
            }
        }
        // Capture the request before suspension. Another waiter may clear loading.
        guard let request = loading else { return }
        do {
            let loaded = try await request.value
            if scene == nil { scene = loaded }
            loading = nil
        } catch {
            if scene == nil { failed = true }
            loading = nil
        }
    }
}

@MainActor
final class HomeGardenScene {
    static let bambooGroveEntrance = SIMD2<Float>(1.82, 2.10)
    let root: Entity
    let camera: PerspectiveCamera
    private(set) var orbitYaw: Float = 0
    private(set) var zoomFactor: Float = 1
    private(set) var panOffset = SIMD2<Float>.zero
    private var templates: [String: Entity] = [:]
    private let groundY: Float = 0.28
    private var caretaker: GardenCaretaker?
    private struct CameraFraming: Equatable {
        let viewport: CGSize
        let zoom: Float
        let pan: SIMD2<Float>
        let yaw: Float
    }
    private var lastCameraFraming: CameraFraming?

    init(root: Entity? = nil, camera: PerspectiveCamera? = nil) {
        self.root = root ?? Entity()
        self.camera = camera ?? PerspectiveCamera()
    }

    func makePresentationCopy() -> HomeGardenScene {
        let copy = HomeGardenScene(root: root.clone(recursive: true))
        copy.camera.camera = camera.camera
        copy.camera.transform = camera.transform
        copy.orbitYaw = orbitYaw
        copy.zoomFactor = zoomFactor
        copy.panOffset = panOffset
        if let character = copy.root.findEntity(named: "garden-caretaker") {
            copy.caretaker = caretaker?.makePresentationCopy(character: character, root: copy.root)
        }
        return copy
    }

    static func make(character: Entity) async throws -> HomeGardenScene {
        let scene = HomeGardenScene()
        // Decode each unique asset once; repeated trees/beds share mesh and textures.
        for name in ["Ground", "House", "SnackStore", "RoundTree", "PearTree", "Bush",
                     "EmptyBed", "Sprout", "Carrot", "Onion", "Stone1", "Stone2", "Board", "WateringCan"] {
            guard let url = Bundle.main.url(forResource: "Garden" + name, withExtension: "usdz") else {
                throw CocoaError(.fileNoSuchFile)
            }
            scene.templates[name] = try await Entity(contentsOf: url)
        }
        scene.compose(character: character)
        scene.templates.removeAll() // Placed instances retain the shared resources.
        return scene
    }

    private func place(_ name: String, width: Float, x: Float, z: Float,
                       y: Float? = nil, angle: Float = 0) -> Entity {
        let entity = templates[name]!.clone(recursive: true)
        return place(entity, width: width, x: x, z: z, y: y, angle: angle)
    }

    @discardableResult
    private func place(_ entity: Entity, width: Float, x: Float, z: Float,
                       y: Float? = nil, angle: Float = 0) -> Entity {
        let bounds = entity.visualBounds(relativeTo: nil)
        let factor = width / max(bounds.extents.x, bounds.extents.z, 0.001)
        entity.scale *= factor
        entity.position -= SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * factor
        let anchor = Entity()
        anchor.position = [x, y ?? groundY, z]
        anchor.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
        anchor.addChild(entity)
        root.addChild(anchor)
        return anchor
    }

    private func compose(character: Entity) {
        let ground = place("Ground", width: 6.3, x: 0, z: 0, y: -0.08)
        let groundBounds = ground.visualBounds(relativeTo: ground)
        ground.scale.y = 0.65
        ground.position.y = groundY - groundBounds.max.y * ground.scale.y
        // Back of the island, facing the camera (+Z).
        place("House", width: 1.55, x: -1.23, z: -1.45, angle: 0.10)
        let store = place("SnackStore", width: 0.83, x: 0.27, z: -1.48, angle: 0.08)
        let hit = Entity()
        hit.name = "garden-snack-store"
        hit.position.y = 0.5
        hit.components.set(InputTargetComponent())
        hit.components.set(CollisionComponent(shapes: [.generateBox(size: [0.9, 1.1, 0.75])]))
        store.addChild(hit)
        let board = place("Board", width: 0.58, x: 1.23, z: -1.38, angle: -0.10)
        let historyHit = Entity()
        historyHit.name = "garden-snack-history"
        historyHit.position.y = 0.4
        historyHit.components.set(InputTargetComponent())
        historyHit.components.set(CollisionComponent(shapes: [.generateBox(size: [0.72, 0.88, 0.35])]))
        board.addChild(historyHit)

        place("PearTree", width: 1.08, x: -0.45, z: -2.40)
        place("PearTree", width: 0.64, x: 0.78, z: -2.35)
        place("RoundTree", width: 0.74, x: 1.77, z: -2.00)
        place("RoundTree", width: 0.88, x: -2.35, z: -0.50)
        place("RoundTree", width: 0.53, x: -2.58, z: 0.42)
        for (x, z): (Float, Float) in [(-2.0, -1.75), (-0.35, -1.72), (0.74, -1.7)] {
            place("Bush", width: 0.42, x: x, z: z)
        }
        for index in 0..<3 {
            place(index == 1 ? "Stone2" : "Stone1", width: 0.30,
                  x: -1.0 + Float(index) * 0.22, z: -0.70 + Float(index) * 0.29)
        }

        // Two groups of six beds leave a central path for Yangpaca.
        let beds: [(Float, Float)] = [(-1.83, 0.77), (-1.04, 0.60), (-1.72, 1.52),
                                     (-0.93, 1.35), (-1.28, 2.15), (-0.47, 1.99),
                                     (1.08, -0.22), (1.87, -0.15), (1.05, 0.57),
                                     (1.86, 0.63), (1.13, 1.33), (1.93, 1.41)]
        var growingBeds: [GardenCaretaker.Bed] = []
        for (index, bed) in beds.enumerated() {
            let stages = ["EmptyBed", "Sprout", index.isMultiple(of: 2) ? "Carrot" : "Onion"].map {
                place($0, width: 0.68, x: bed.0, z: bed.1, angle: Float(index % 2) * 0.08)
            }
            for (stage, entity) in stages.enumerated() { entity.name = "garden-bed-\(index)-stage-\(stage)" }
            growingBeds.append(.init(position: [bed.0, bed.1], stages: stages, growth: index % 2))
        }
        let movingCharacter = place(character, width: 0.70, x: 0, z: 0.64, angle: 0.18)
        movingCharacter.name = "garden-caretaker"
        let characterBounds = movingCharacter.visualBounds(relativeTo: movingCharacter)
        let characterHit = Entity()
        characterHit.name = "garden-character-snack-list"
        characterHit.position = characterBounds.center
        characterHit.components.set(InputTargetComponent())
        characterHit.components.set(CollisionComponent(shapes: [
            .generateBox(size: characterBounds.extents)
        ]))
        movingCharacter.addChild(characterHit)
        addMailbox(x: -0.35, z: 2.65)
        addBambooGrove()

        var obstacles = beds.map {
            GardenWalkingPath.Obstacle(center: [$0.0, $0.1], halfSize: [0.34, 0.34])
        }
        let scenery: [(SIMD2<Float>, SIMD2<Float>)] = [
            ([-1.23, -1.45], [0.78, 0.60]), ([0.27, -1.48], [0.43, 0.40]),
            ([1.23, -1.38], [0.32, 0.30]), ([-0.45, -2.40], [0.45, 0.45]),
            ([0.78, -2.35], [0.30, 0.30]), ([1.77, -2.0], [0.35, 0.35]),
            ([-2.35, -0.50], [0.40, 0.40]), ([-2.58, 0.42], [0.25, 0.25]),
            ([-0.35, 2.65], [0.18, 0.15])
        ]
        obstacles += scenery.map { .init(center: $0.0, halfSize: $0.1) }
        caretaker = GardenCaretaker(character: movingCharacter, groundY: groundY,
                                    beds: growingBeds, obstacles: obstacles, root: root,
                                    wateringCanModel: templates["WateringCan"]!.clone(recursive: true))

        let light = DirectionalLight()
        light.light.intensity = 1800
        light.look(at: [0, 0, 0], from: [-3, 7, 5], relativeTo: nil)
        root.addChild(light)
        camera.camera.fieldOfViewInDegrees = SceneCameraStyle.fieldOfView
        camera.camera.near = 0.05
        camera.camera.far = 60
    }

    private func addMailbox(x: Float, z: Float) {
        let marker = Entity()
        let wood = SimpleMaterial(color: .init(red: 0.56, green: 0.28, blue: 0.10, alpha: 1), roughness: 0.8, isMetallic: false)
        let post = ModelEntity(mesh: .generateBox(size: [0.07, 0.30, 0.07]), materials: [wood])
        post.position.y = 0.15
        marker.addChild(post)
        let sign = ModelEntity(mesh: .generateBox(size: [0.34, 0.24, 0.07], cornerRadius: 0.015), materials: [wood])
        sign.position.y = 0.35
        marker.addChild(sign)
        let envelope = ModelEntity(mesh: .generateBox(size: [0.23, 0.14, 0.015]),
                                  materials: [SimpleMaterial(color: .init(white: 0.96, alpha: 1), isMetallic: false)])
        envelope.position = [0, 0.35, 0.045]
        marker.addChild(envelope)
        let seal = ModelEntity(mesh: .generateSphere(radius: 0.025),
                              materials: [SimpleMaterial(color: .init(red: 0.23, green: 0.48, blue: 0.16, alpha: 1), isMetallic: false)])
        seal.position = [0, 0.36, 0.06]
        marker.addChild(seal)
        marker.position = [x, groundY, z]
        marker.orientation = simd_quatf(angle: 0.15, axis: [0, 1, 0])
        root.addChild(marker)
    }

    /// Temporary geometry; replace this visual child with the future grove asset.
    /// Keep the input target and entrance independent of the artwork.
    private func addBambooGrove() {
        let grove = Entity()
        grove.name = "garden-bamboo-grove"
        grove.position = [2.50, groundY, 1.60]
        let visual = Entity()
        visual.name = "garden-bamboo-grove-visual"
        grove.addChild(visual)
        let green = SimpleMaterial(color: .init(red: 0.30, green: 0.53, blue: 0.24, alpha: 1),
                                   roughness: 0.85, isMetallic: false)
        let paleGreen = SimpleMaterial(color: .init(red: 0.62, green: 0.74, blue: 0.37, alpha: 1),
                                       roughness: 0.85, isMetallic: false)
        for (index, x): (Int, Float) in [-0.23, 0, 0.23].enumerated() {
            let height: Float = index == 1 ? 1.14 : 0.92
            let stalk = ModelEntity(mesh: .generateCylinder(height: height, radius: 0.045), materials: [green])
            stalk.position = [x, height / 2, 0]
            visual.addChild(stalk)
            for level in 1...3 {
                let joint = ModelEntity(mesh: .generateCylinder(height: 0.025, radius: 0.052), materials: [paleGreen])
                joint.position = [x, Float(level) * height / 4, 0]
                visual.addChild(joint)
                let leaf = ModelEntity(mesh: .generateSphere(radius: 1), materials: [green])
                let side: Float = (level + index).isMultiple(of: 2) ? 1 : -1
                leaf.scale = [0.16, 0.045, 0.055]
                leaf.orientation = simd_quatf(angle: side * 0.45, axis: [0, 0, 1])
                leaf.position = [x + side * 0.12, Float(level) * height / 4 + 0.05, 0]
                visual.addChild(leaf)
            }
        }
        let sign = ModelEntity(mesh: .generateBox(size: [0.80, 0.25, 0.06], cornerRadius: 0.03),
                               materials: [SimpleMaterial(color: .init(red: 0.98, green: 0.94, blue: 0.80, alpha: 1),
                                                          roughness: 0.9, isMetallic: false)])
        sign.position = [0, 0.24, 0.12]
        visual.addChild(sign)
        let text = ModelEntity(mesh: .generateText("대나무 숲", extrusionDepth: 0.001,
                                                   font: .systemFont(ofSize: 0.14, weight: .bold)),
                               materials: [green])
        let bounds = text.visualBounds(relativeTo: nil)
        text.position = [-bounds.center.x, 0.24 - bounds.center.y, 0.155]
        visual.addChild(text)
        let hit = Entity()
        hit.name = "garden-bamboo-grove-button"
        hit.position.y = 0.55
        hit.components.set(InputTargetComponent())
        hit.components.set(CollisionComponent(shapes: [.generateBox(size: [0.95, 1.20, 0.60])]))
        grove.addChild(hit)
        root.addChild(grove)
    }

    @discardableResult
    func walkToBambooGrove(onArrival: @escaping () -> Void) -> Bool {
        caretaker?.walkToBambooGrove(onArrival: onArrival) ?? false
    }

    func setOrbitYaw(_ yaw: Float, viewport: CGSize) {
        guard yaw.isFinite else { return }
        orbitYaw = yaw.truncatingRemainder(dividingBy: 2 * .pi)
        fitCamera(to: viewport)
    }

    func setZoom(_ factor: Float, viewport: CGSize) {
        guard factor.isFinite else { return }
        zoomFactor = min(2.5, max(0.85, factor))
        fitCamera(to: viewport)
    }

    func setPan(_ offset: SIMD2<Float>, viewport: CGSize) {
        guard offset.x.isFinite, offset.y.isFinite else { return }
        panOffset = SIMD2(offset.x, 0)
        fitCamera(to: viewport)
    }

    func pan(from start: SIMD2<Float>, translation: CGSize, viewport: CGSize) {
        guard viewport.width > 0, viewport.height > 0 else { return }
        let pointsToWorld = 2 * cameraDistance(for: viewport)
            * tan(SceneCameraStyle.fieldOfView * .pi / 360) / Float(viewport.height)
        setPan(start + SIMD2(-Float(translation.width), Float(translation.height)) * pointsToWorld,
               viewport: viewport)
    }

    func start(in content: RealityViewCameraContent) {
        caretaker?.start(in: content)
    }

    func makeOnboardingPreview() -> Entity {
        // Demonstration growth changes only this clone, never the live garden.
        root.clone(recursive: true)
    }

    func setActive(_ active: Bool, reduceMotion: Bool) {
        caretaker?.setActive(active, reduceMotion: reduceMotion)
    }

    private func cameraDistance(for size: CGSize) -> Float {
        // Fit the island's width as well as its height on compact portrait screens.
        let aspect = Float(size.width / size.height)
        let verticalHalfFOV = SceneCameraStyle.fieldOfView * .pi / 360
        let minimumDistance = 10.8 * SceneCameraStyle.distanceScale(from: 35)
        return max(minimumDistance, 3.55 / (tan(verticalHalfFOV) * aspect)) / zoomFactor
    }

    func fitCamera(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard lastCameraFraming != CameraFraming(viewport: size, zoom: zoomFactor, pan: panOffset, yaw: orbitYaw) else { return }
        let distance = cameraDistance(for: size)
        let halfWidth = distance * tan(SceneCameraStyle.fieldOfView * .pi / 360)
            * Float(size.width / size.height)
        // Reapply after zoom/resize as well as pan so a previously valid offset
        // cannot leave the island off-screen when the framing changes.
        panOffset = SIMD2(GardenCameraBounds.clamp(panOffset.x, viewportHalfWidth: halfWidth), 0)
        let initialDirection = simd_normalize(SIMD3<Float>(3.6, 7.6, 10))
        let direction = simd_quatf(angle: orbitYaw, axis: [0, 1, 0]).act(initialDirection)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), direction))
        let up = simd_cross(direction, right)
        let target = SIMD3<Float>(0, 0.5, 0) + right * panOffset.x + up * panOffset.y
        camera.look(at: target, from: target + direction * distance, relativeTo: nil)
        lastCameraFraming = CameraFraming(viewport: size, zoom: zoomFactor, pan: panOffset, yaw: orbitYaw)
    }
}
