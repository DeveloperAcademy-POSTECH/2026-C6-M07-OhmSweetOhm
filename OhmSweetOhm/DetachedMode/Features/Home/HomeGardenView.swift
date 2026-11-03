import Combine
import RealityKit
import SwiftUI

struct HomeGardenView: View {
    @EnvironmentObject private var garden: HomeGardenStore
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    var onOpenRefrigerator: () -> Void
    var onOpenHistory: () -> Void
    @State private var dragStartPan: SIMD2<Float>?
    @State private var pinchStartZoom: Float?
    @State private var isVisible = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let scene = garden.scene {
                    RealityView { content in
                        content.camera = .virtual
                        content.add(scene.root)
                        content.add(scene.camera)
                        scene.fitCamera(to: geometry.size)
                        scene.start(in: content)
                    } update: { _ in
                        scene.fitCamera(to: geometry.size)
                        scene.setActive(isVisible && scenePhase == .active, reduceMotion: reduceMotion)
                    }
                    .realityViewCameraControls(.none)
                    .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { event in
                        if event.entity.name == "garden-snack-store" { onOpenRefrigerator() }
                        if event.entity.name == "garden-snack-history" { onOpenHistory() }
                    })
                    .gesture(GardenPanGesture { gesture in
                        switch gesture.state {
                        case .began:
                            dragStartPan = scene.panOffset
                        case .changed:
                            guard pinchStartZoom == nil, let start = dragStartPan else { return }
                            let translation = gesture.translation(in: gesture.view)
                            scene.pan(from: start, translation: CGSize(width: translation.x, height: 0),
                                      viewport: geometry.size)
                        case .ended, .cancelled, .failed:
                            dragStartPan = nil
                        default: break
                        }
                    })
                    .gesture(GardenPinchGesture { gesture in
                        switch gesture.state {
                        case .began:
                            dragStartPan = nil
                            pinchStartZoom = scene.zoomFactor
                        case .changed, .ended:
                            if let start = pinchStartZoom {
                                scene.setZoom(start * Float(gesture.scale), viewport: geometry.size)
                            }
                            if gesture.state == .ended { pinchStartZoom = nil }
                        case .cancelled, .failed:
                            pinchStartZoom = nil
                        default: break
                        }
                    })
                    .accessibilityLabel("양파카가 돌아다니며 밭을 돌보는 3D 정원")
                    .accessibilityHint("한 손가락으로 드래그하면 좌우로 이동하고, 두 손가락을 벌리거나 오므리면 확대·축소해요")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: scene.setPan(scene.panOffset + SIMD2(0.5, 0), viewport: geometry.size)
                        case .decrement: scene.setPan(scene.panOffset + SIMD2(-0.5, 0), viewport: geometry.size)
                        @unknown default: break
                        }
                    }
                    .accessibilityAction(named: "간식 창고 열기", onOpenRefrigerator)
                    .accessibilityAction(named: "먹은 간식 기록 보기", onOpenHistory)
                    .accessibilityAction(named: "정원 확대") {
                        scene.setZoom(scene.zoomFactor * 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 축소") {
                        scene.setZoom(scene.zoomFactor / 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "기본 배율로 보기") {
                        scene.setZoom(1, viewport: geometry.size)
                        scene.setPan(.zero, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 왼쪽 보기") {
                        scene.setPan(scene.panOffset + SIMD2(-0.5, 0), viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 오른쪽 보기") {
                        scene.setPan(scene.panOffset + SIMD2(0.5, 0), viewport: geometry.size)
                    }
                } else {
                    ZStack {
                        Image("HomeGarden").resizable().scaledToFit().opacity(0.35)
                        if garden.failed {
                            Button("정원 다시 불러오기") {
                                Task { await garden.load(characterAssets: characterAssets) }
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            ProgressView("양파카의 정원을 준비하고 있어요")
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task { await garden.load(characterAssets: characterAssets) }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            dragStartPan = nil
            pinchStartZoom = nil
            garden.scene?.setActive(false, reduceMotion: reduceMotion)
        }
    }
}

/// Owns the composed scene for this app run, including navigation away and back.
@MainActor
final class HomeGardenStore: ObservableObject {
    @Published private(set) var scene: HomeGardenScene?
    @Published private(set) var failed = false
    private var loading: Task<HomeGardenScene, Error>?

    func load(characterAssets: CharacterAssetStore) async {
        guard scene == nil else { return }
        if loading == nil {
            failed = false
            loading = Task {
                try await HomeGardenScene.make(character: characterAssets.makeInstance())
            }
        }
        do {
            scene = try await loading?.value
            loading = nil
        } catch {
            failed = true
            loading = nil
        }
    }
}

@MainActor
final class HomeGardenScene {
    let root = Entity()
    let camera = PerspectiveCamera()
    private(set) var orbitYaw: Float = 0
    private(set) var zoomFactor: Float = 1
    private(set) var panOffset = SIMD2<Float>.zero
    private var templates: [String: Entity] = [:]
    private let groundY: Float = 0.28
    private var caretaker: GardenCaretaker?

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
        addMailbox(x: -0.35, z: 2.65)
        addMailbox(x: 2.35, z: 1.9)

        var obstacles = beds.map {
            GardenWalkingPath.Obstacle(center: [$0.0, $0.1], halfSize: [0.34, 0.34])
        }
        let scenery: [(SIMD2<Float>, SIMD2<Float>)] = [
            ([-1.23, -1.45], [0.78, 0.60]), ([0.27, -1.48], [0.43, 0.40]),
            ([1.23, -1.38], [0.32, 0.30]), ([-0.45, -2.40], [0.45, 0.45]),
            ([0.78, -2.35], [0.30, 0.30]), ([1.77, -2.0], [0.35, 0.35]),
            ([-2.35, -0.50], [0.40, 0.40]), ([-2.58, 0.42], [0.25, 0.25]),
            ([-0.35, 2.65], [0.18, 0.15]), ([2.35, 1.90], [0.18, 0.15])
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
    }
}
