import Combine
import RealityKit
import SwiftUI
#if DEBUG
import Darwin
#endif

/// House and alpaca share a camera and depth buffer, so the doorway actually occludes the animal.
struct OSOHomeModelView: UIViewRepresentable {
    @EnvironmentObject private var sceneStore: SceneStore
    let plotStages: [Int]
    let lowerRowY: Double
    let characterX: Double
    let characterY: Double
    let isWalking: Bool
    let isSinging: Bool
    let direction: Double
    let laneDirection: Double
    let neckStretch: Float
    let isWatering: Bool
    let isEating: Bool
    let emotion: OSOEmotion
    let animates: Bool
    let visit: OSOHouseVisit?
    let visitTime: TimeInterval
    let reduceMotion: Bool
    var onReady: @MainActor () -> Void = {}

    /// Owned above the portrait/landscape branch so the loaded scene survives rotation.
    @MainActor final class SceneStore: ObservableObject {
        fileprivate var view: FarmARView?
        fileprivate let coordinator = Coordinator()
    }

    func makeCoordinator() -> Coordinator { sceneStore.coordinator }

    func makeUIView(context: Context) -> FarmARView {
        let coordinator = context.coordinator
        coordinator.input = self
        if let view = sceneStore.view {
            view.isHidden = false
            view.onLayout = { [weak coordinator] in coordinator?.update() }
            coordinator.update()
            if coordinator.isReady {
                // Restore the new home view's controls after SwiftUI finishes mounting it.
                Task { @MainActor [weak coordinator] in
                    coordinator?.input?.onReady()
                }
            }
            return view
        }
#if DEBUG
        let loadTrace = LoadTrace()
#endif
        let view = FarmARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.environment.background = .color(.clear)
        view.isUserInteractionEnabled = false
        sceneStore.view = view
        coordinator.install(in: view)
#if DEBUG
        loadTrace.mark("view and scene setup")
#endif
        view.onLayout = { [weak coordinator] in coordinator?.update() }
        coordinator.loadTask = Task { @MainActor [weak coordinator] in
            do {
                let house = try await Entity(named: "home.usdz", in: .main)
#if DEBUG
                loadTrace.mark("home.usdz loaded")
#endif
                guard !Task.isCancelled, let coordinator else { return }
                coordinator.installHouse(house)
#if DEBUG
                loadTrace.mark("house installed")
#endif
                let alpaca = try await Entity(named: "Yangpaka.usdz", in: .main)
#if DEBUG
                loadTrace.mark("Yangpaka.usdz loaded")
#endif
                guard !Task.isCancelled else { return }
                coordinator.installAlpaca(alpaca)
#if DEBUG
                loadTrace.mark("alpaca installed")
#endif
                if let can = try? await Entity(named: "WateringCan.usdz", in: .main), !Task.isCancelled {
#if DEBUG
                    loadTrace.mark("WateringCan.usdz loaded")
#endif
                    coordinator.installWateringCan(can)
                }
#if DEBUG
                loadTrace.mark("scene ready (before onReady)")
#endif
                coordinator.isReady = true
                coordinator.input?.onReady()
            } catch {
                #if DEBUG
                print("농장 3D 모델을 불러오지 못했습니다: \(error.localizedDescription)")
                #endif
            }
        }
        return view
    }

#if DEBUG
    /// Measures CPU-side asset loading and installation, not first-frame GPU presentation.
    @MainActor private final class LoadTrace {
        private let startedAt = ProcessInfo.processInfo.systemUptime
        private var previousAt: TimeInterval

        init() { previousAt = startedAt }

        func mark(_ stage: String) {
            let now = ProcessInfo.processInfo.systemUptime
            print(String(format: "[Farm3DLoad] %@ | stage=%.3fs total=%.3fs", stage, now - previousAt, now - startedAt))
            fflush(stdout)
            previousAt = now
        }
    }
#endif

    func updateUIView(_ view: FarmARView, context: Context) {
        context.coordinator.input = self
        context.coordinator.update()
    }

    static func dismantleUIView(_ view: FarmARView, coordinator: Coordinator) {
        // Rotation detaches the view, but keeps assets and an in-flight load alive.
        coordinator.input = nil
        coordinator.rig.setAnimating(false)
        view.isHidden = true
        view.onLayout = nil
    }

    final class FarmARView: ARView {
        var onLayout: (() -> Void)?
        override func layoutSubviews() { super.layoutSubviews(); onLayout?() }
    }

    @MainActor final class Coordinator {
        var input: OSOHomeModelView?
        var loadTask: Task<Void, Never>?
        var isReady = false
        let rig = OSOSheepModelView.Coordinator()
        private weak var view: ARView?
        private let anchor = AnchorEntity(world: .zero)
        private let camera = PerspectiveCamera()
        private let housePlacement = Entity()
        private let alpacaPlacement = Entity()
        private var plotPlanes: [ModelEntity] = []
        private var plotMaterials: [Int: UnlitMaterial] = [:]
        private var renderedPlotStages = [Int](repeating: -99, count: 6)
        private var house: Entity?
        private var alpaca: Entity?
        private let wateringGrip = Entity()
        private var wateringCan: Entity?
        private var droplets: [ModelEntity] = []
        private var wateringTime: Float = 0
        // Measured in the source asset's Y-up coordinate system.
        private let canHandle = SIMD3<Float>(0.74, 0.02, 0)
        private let canSpout = SIMD3<Float>(-0.92, 0.50, 0)
        private let canScale: Float = 0.27
        private let thoughtBubble = UIView()
        private var door: Entity?
        private var doorRest = simd_quatf(angle: 0, axis: [0, 1, 0])
        private var houseBounds = BoundingBox(min: [-0.84, -0.89, -0.95], max: [0.84, 0.89, 0.95])
        private var alpacaBounds = BoundingBox(min: [-0.5, 0, -0.5], max: [0.5, 2, 0.5])
        private let eye = SIMD3<Float>(0, 4.5, 13)
        private let forward = simd_normalize(SIMD3<Float>(0, -4.5, -13))
        private let right = SIMD3<Float>(1, 0, 0)
        private var up: SIMD3<Float> { simd_cross(right, forward) }
        private let tangent = tan(Float.pi * 35 / 360)

        func install(in view: ARView) {
            self.view = view
            installThoughtBubble(in: view)
            installPlotPlanes()
            camera.camera.fieldOfViewInDegrees = 35
            camera.look(at: .zero, from: eye, relativeTo: nil)
            anchor.addChild(camera)
            anchor.addChild(housePlacement)
            anchor.addChild(alpacaPlacement)
            alpacaPlacement.addChild(wateringGrip)
            wateringGrip.isEnabled = false
            rig.onPoseUpdated = { [weak self] time in self?.updateWateringCan(elapsedTime: time) }
            for (position, intensity) in [(SIMD3<Float>(-3, 8, 5), Float(1_800)), (SIMD3<Float>(5, 4, -2), Float(700))] {
                let light = DirectionalLight()
                light.light.intensity = intensity
                light.look(at: .zero, from: position, relativeTo: nil)
                anchor.addChild(light)
            }
            view.scene.addAnchor(anchor)
        }

        private func installPlotPlanes() {
            for stage in -1...2 {
                guard let pixels = OSOFarmSprites.sprite(stage: stage)?.image.cgImage else { continue }
                do {
                    let texture = try TextureResource.generate(from: pixels, options: .init(semantic: .color))
                    var material = UnlitMaterial(applyPostProcessToneMap: false)
                    material.color = .init(texture: .init(texture))
                    material.blending = .transparent(opacity: .init(floatLiteral: 1))
                    material.opacityThreshold = 0.03
                    material.readsDepth = true
                    material.writesDepth = true
                    plotMaterials[stage] = material
                } catch {
                    #if DEBUG
                    print("밭 텍스처 생성 실패: \(error)")
                    #endif
                }
            }
            for index in 0..<OSOCareRules.plotCount {
                let plane = ModelEntity(mesh: .generatePlane(width: 1, height: 1), materials: [])
                plane.name = "FarmPlot\(index)"
                anchor.addChild(plane)
                plotPlanes.append(plane)
            }
        }

        private func updatePlotPlanes() {
            guard let input else { return }
            for (index, plane) in plotPlanes.enumerated() {
                let stage = input.plotStages.indices.contains(index) ? input.plotStages[index] : -1
                guard let sprite = OSOFarmSprites.sprite(stage: stage), let material = plotMaterials[stage] else { continue }
                if renderedPlotStages[index] != stage {
                    plane.model?.materials = [material]
                    renderedPlotStages[index] = stage
                }
                let position = OSOFarmLife.plotPosition(index, lowerRowY: input.lowerRowY)
                let d = depth(ground(x: position.x, y: OSOFarmLife.plotDepthY(index, lowerRowY: input.lowerRowY)))
                let canvas = sprite.image.size
                let footprint = sprite.footprint
                let width = Float(canvas.width / footprint.width) * 0.29 * 0.80
                let height = Float(canvas.height / footprint.height) * 0.29 * aspect * 0.41
                let x = Float(position.x) + Float((canvas.width / 2 - footprint.midX) / footprint.width) * 0.29 * 0.80
                let y = Float(position.y) + 0.29 * aspect * 0.08
                    + Float((canvas.height / 2 - footprint.midY) / footprint.height) * 0.29 * aspect * 0.41
                let ray = forward + right * (x - 0.5) * 2 * tangent * aspect + up * (0.5 - y) * 2 * tangent
                plane.position = eye + ray * d
                plane.orientation = camera.orientation
                plane.scale = [width * 2 * tangent * aspect * d, height * 2 * tangent * d, 1]
            }
        }

        private func installThoughtBubble(in view: ARView) {
            thoughtBubble.frame.size = CGSize(width: 74, height: 78)
            thoughtBubble.isUserInteractionEnabled = false
            thoughtBubble.isHidden = true
            let capsule = UIView(frame: CGRect(x: 0, y: 0, width: 74, height: 56))
            capsule.backgroundColor = UIColor.white.withAlphaComponent(0.94)
            capsule.layer.cornerRadius = 28
            let carrot = UIImageView(image: UIImage(named: "SnackCarrot"))
            carrot.contentMode = .scaleAspectFit
            carrot.frame = CGRect(x: 15, y: 6, width: 44, height: 44)
            capsule.addSubview(carrot)
            thoughtBubble.addSubview(capsule)
            for (x, y, size) in [(28.0, 60.0, 9.0), (21.0, 73.0, 5.0)] {
                let dot = UIView(frame: CGRect(x: x, y: y, width: size, height: size))
                dot.backgroundColor = capsule.backgroundColor
                dot.layer.cornerRadius = size / 2
                thoughtBubble.addSubview(dot)
            }
            view.addSubview(thoughtBubble)
        }

        func installHouse(_ entity: Entity) {
            entity.stopAllAnimations(recursive: true)
            houseBounds = entity.visualBounds(relativeTo: nil)
            house = entity
            door = entity.findEntity(named: "DoorHinge")
            doorRest = door?.orientation ?? doorRest
            housePlacement.addChild(entity)
            update()
        }

        func installAlpaca(_ entity: Entity) {
            entity.stopAllAnimations(recursive: true)
            rig.brightenWool(in: entity)
            alpacaBounds = entity.visualBounds(relativeTo: nil)
            // Normalize in the model's local space. Placement and heading live in a parent entity.
            let scale: Float = 1 / max(0.001, alpacaBounds.extents.y)
            entity.scale = SIMD3(repeating: scale)
            entity.position = SIMD3(-alpacaBounds.center.x, -alpacaBounds.min.y, -alpacaBounds.center.z) * scale
            alpacaPlacement.addChild(entity)
            alpaca = entity
            rig.prepareWalkAnimation(for: entity)
            update()
        }

        func installWateringCan(_ entity: Entity) {
            entity.stopAllAnimations(recursive: true)
            // A domed orange lid seats over the original open filling rim in source coordinates.
            let lidMaterial = SimpleMaterial(color: UIColor(red: 0.96, green: 0.46, blue: 0.12, alpha: 1), roughness: 0.65, isMetallic: false)
            let lid = ModelEntity(mesh: .generateSphere(radius: 1), materials: [lidMaterial])
            lid.name = "WateringCanLid"
            lid.scale = [0.28, 0.045, 0.27]
            lid.position = [0.22, 0.365, 0]
            entity.addChild(lid)
            let knob = ModelEntity(mesh: .generateSphere(radius: 1), materials: [lidMaterial])
            knob.name = "WateringCanLidKnob"
            knob.scale = [0.045, 0.045, 0.045]
            knob.position = [0.22, 0.438, 0]
            entity.addChild(knob)
            entity.scale = SIMD3(repeating: canScale)
            entity.position = -canHandle * canScale
            wateringGrip.addChild(entity)
            wateringCan = entity
            let water = SimpleMaterial(color: UIColor(red: 0.3, green: 0.77, blue: 1, alpha: 0.85), roughness: 0.2, isMetallic: false)
            for _ in 0..<10 {
                let drop = ModelEntity(mesh: .generateSphere(radius: 0.009), materials: [water])
                drop.scale = [0.8, 1.9, 0.8]
                drop.isEnabled = false
                alpacaPlacement.addChild(drop)
                droplets.append(drop)
            }
            updateWateringCan(elapsedTime: 0)
        }

        private func updateWateringCan(elapsedTime: Float) {
            wateringTime = elapsedTime
            guard let input, let can = wateringCan, rig.isWatering, input.visit == nil,
                  let hand = rig.jointPosition(named: "arm_R", offset: [0, 0.27, 0], relativeTo: alpacaPlacement) else {
                wateringGrip.isEnabled = false
                for drop in droplets { drop.isEnabled = false }
                return
            }
            wateringGrip.isEnabled = true
            wateringGrip.position = hand
            let sway = input.animates ? sin(elapsedTime * 2.2) * 0.06 : 0
            // Lift the right hand forward and pour onto the plot in front, rather than beside it.
            wateringGrip.orientation = simd_quatf(angle: 0.68 + sway, axis: [1, 0, 0])
                * simd_quatf(angle: 1.0, axis: [0, 1, 0])
            let spout = can.convert(position: canSpout, to: alpacaPlacement)
            let tipDirection = wateringGrip.orientation.act(SIMD3<Float>(-1, 0, 0))
            let horizontal = SIMD3<Float>(tipDirection.x, 0, tipDirection.z)
            let flight = sqrt(max(0.02, spout.y) / 0.8)
            for (index, drop) in droplets.enumerated() {
                let phase = (elapsedTime * 1.7 + Float(index) / Float(droplets.count)).truncatingRemainder(dividingBy: 1)
                let t = phase * flight
                drop.position = spout + horizontal * (t * 0.12) + SIMD3(0, -0.8 * t * t, 0)
                drop.isEnabled = true
            }
        }

        private var aspect: Float {
            guard let view, view.bounds.height > 0 else { return 0.46 }
            return Float(view.bounds.width / view.bounds.height)
        }

        /// Perspective ray/ground intersection, matching normalized SwiftUI farm coordinates.
        private func ground(x: Double, y: Double) -> SIMD3<Float> {
            let ray = forward + right * Float((x - 0.5) * 2) * tangent * aspect
                + up * Float((0.5 - y) * 2) * tangent
            let distance = -eye.y / min(-0.001, ray.y)
            return eye + ray * distance
        }

        private func depth(_ point: SIMD3<Float>) -> Float { simd_dot(point - eye, forward) }

        func update() {
            guard let input, let view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            updatePlotPlanes()
            let houseGround = ground(x: 0.23, y: 0.47)
            let houseScale = depth(houseGround) * 2 * tangent * aspect * (0.36 * 0.9) / max(0.001, houseBounds.extents.x)
            housePlacement.position = houseGround
            house?.scale = SIMD3(repeating: houseScale)
            let houseOffset = SIMD3(-houseBounds.center.x, -houseBounds.min.y, -houseBounds.center.z) * houseScale
            house?.position = houseOffset
            let doorway = houseGround + houseOffset + SIMD3<Float>(0, -0.89, 0.78) * houseScale
            let outside = doorway + SIMD3<Float>(0, 0, OSOHouseVisit.outsideDistance) * houseScale
            let inside = doorway + SIMD3<Float>(0, 0, OSOHouseVisit.insideDistance) * houseScale
            let outdoor = ground(x: input.characterX, y: input.characterY + 0.06)
            var placement = outdoor
            var size: Float = depth(ground(x: 0.5, y: 0.5)) * 2 * tangent * 0.12 / max(0.1, up.y)
            let visitScale = min(Float(0.75), houseScale * 0.78 / max(0.001, size))
            var heading: Float = input.isWalking && input.laneDirection < 0 ? .pi : 0
            var doorOpen: Double = 0
            var walking = input.isWalking
            var visiting = false
            if let visit = input.visit {
                visiting = true
                let sample = visit.sample(at: input.visitTime)
                let origin = ground(x: visit.originX, y: visit.originY + 0.06)
                let t = Float(sample.progress)
                let projectedOutside = view.project(outside)
                let outsidePoint = OSOFarmLife.Point(x: projectedOutside.map { Double($0.x / view.bounds.width) } ?? 0.23,
                                                     y: projectedOutside.map { Double($0.y / view.bounds.height) } ?? 0.51)
                func visitTravel(from: OSOFarmLife.Point, to: OSOFarmLife.Point) -> (position: SIMD3<Float>, heading: Float) {
                    let motion = OSOFarmLife.travel(from: from, to: to, progress: sample.progress, lowerRowY: input.lowerRowY)
                    let point = ground(x: motion.point.x, y: motion.point.y)
                    let next = ground(x: motion.point.x + motion.dx * 0.01, y: motion.point.y + motion.dy * 0.01)
                    return (point, atan2(next.x - point.x, next.z - point.z))
                }
                walking = sample.walking
                doorOpen = sample.doorOpen
                switch sample.phase {
                case .approach:
                    let motion = visitTravel(from: .init(x: visit.originX, y: visit.originY + 0.06), to: outsidePoint)
                    placement = motion.position
                    size *= 1 - t * (1 - visitScale)
                    heading = motion.heading
                case .openingToEnter:
                    placement = outside; size *= visitScale; heading = .pi
                case .entering:
                    placement = simd_mix(outside, inside, SIMD3(repeating: t)); size *= visitScale; heading = .pi
                case .closingInside, .resting, .openingToExit:
                    placement = inside; size *= visitScale
                case .exiting:
                    placement = simd_mix(inside, outside, SIMD3(repeating: t)); size *= visitScale
                case .closingOutside:
                    placement = outside; size *= visitScale
                case .returning:
                    let motion = visitTravel(from: outsidePoint, to: .init(x: visit.originX, y: visit.originY + 0.06))
                    placement = motion.position
                    size *= visitScale + t * (1 - visitScale)
                    heading = motion.heading
                }
                if input.reduceMotion {
                    placement = sample.inside ? inside : (sample.phase == .returning ? origin : outside)
                    walking = false
                }
            }
            #if DEBUG
            // Asset comparison fixture only: keep all six tray footprints visible.
            alpacaPlacement.isEnabled = OSOCarePreview.scenario != "plotSizes"
            #endif
            alpacaPlacement.position = placement
            alpacaPlacement.scale = SIMD3(repeating: size)
            let orientation = simd_quatf(angle: heading, axis: [0, 1, 0])
            alpacaPlacement.orientation = !visiting && input.animates
                ? simd_slerp(alpacaPlacement.orientation, orientation, 0.28) : orientation
            door?.orientation = doorRest * simd_quatf(angle: -Float(doorOpen) * OSOHouseVisit.doorAngle, axis: [0, 1, 0])
            // Project the actual head, including house/meal travel, rather than a stale farm coordinate.
            let thinking = walking && !input.isSinging && (visiting || (!input.isWatering && input.neckStretch < 0.01))
                && (!visiting || placement.z > doorway.z + houseScale * 0.2)
            if thinking, alpaca != nil, let head = view.project(placement + SIMD3(0, size * 1.08, 0)) {
                thoughtBubble.center = CGPoint(x: head.x, y: head.y - 43)
                thoughtBubble.isHidden = false
            } else {
                thoughtBubble.isHidden = true
            }
            rig.setWalking(walking && input.animates)
            rig.setSinging(input.isSinging && !visiting)
            rig.setMovementDirection(visiting || input.isWatering || (input.isWalking && input.laneDirection != 0) ? 0 : Float(input.direction))
            rig.neckStretch = visiting ? 0 : input.neckStretch
            rig.isWatering = !visiting && input.isWatering
            rig.isEating = !visiting && input.isEating
            rig.emotion = input.emotion
            rig.setAnimating(input.animates)
            if !input.animates { rig.applyStaticPose() }
            updateWateringCan(elapsedTime: wateringTime)
        }
    }
}
