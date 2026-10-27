import RealityKit
import SwiftUI

/// An empty trough remains visible; each harvested bale is a separate Meshy entity.
struct OSOHayStorageView: UIViewRepresentable {
    let quantity: Int
    var spoiledQuantity: Int = 0
    var animatesStacking = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> OSOHaySceneView {
        let view = OSOHaySceneView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.environment.background = .color(.clear)
        view.isUserInteractionEnabled = false
        let coordinator = context.coordinator
        coordinator.reduceMotion = reduceMotion || !animatesStacking
        coordinator.install(in: view)
        coordinator.setQuantity(quantity, spoiled: spoiledQuantity)
        view.onLayout = { [weak coordinator] _ in coordinator?.fitCamera() }
        coordinator.loadTask = Task { @MainActor [weak coordinator] in
            do {
                if let trough = try? await Entity(named: "FeedingTrough.usdz", in: .main) {
                    guard !Task.isCancelled, let coordinator else { return }
                    coordinator.installTrough(trough)
                }
                let asset = try await Entity(named: "HayBale.usdz", in: .main)
                guard !Task.isCancelled, let coordinator else { return }
                asset.stopAllAnimations(recursive: true)
                let bounds = asset.visualBounds(relativeTo: nil)
                let longest = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
                guard longest > 0 else { return }
                let scale: Float = 1.2 / longest
                asset.scale = SIMD3(repeating: scale)
                asset.position = SIMD3(-bounds.center.x * scale, -bounds.min.y * scale, -bounds.center.z * scale)
                let template = Entity()
                template.addChild(asset)
                coordinator.template = template
                coordinator.baleSize = bounds.extents * scale
                coordinator.reconcile()
            } catch {
                #if DEBUG
                    print("건초 USDZ 에셋을 불러오지 못했습니다: \(error.localizedDescription)")
                #endif
            }
        }
        return view
    }

    func updateUIView(_ view: OSOHaySceneView, context: Context) {
        context.coordinator.reduceMotion = reduceMotion || !animatesStacking
        context.coordinator.setQuantity(quantity, spoiled: spoiledQuantity)
    }

    static func dismantleUIView(_ view: OSOHaySceneView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        coordinator.stackingTask?.cancel()
        view.onLayout = nil
        view.scene.anchors.removeAll()
    }

    final class OSOHaySceneView: ARView {
        var onLayout: ((CGSize) -> Void)?
        override func layoutSubviews() {
            super.layoutSubviews()
            onLayout?(bounds.size)
        }
    }

    @MainActor final class Coordinator {
        weak var view: ARView?
        var loadTask: Task<Void, Never>?
        var stackingTask: Task<Void, Never>?
        var template: Entity?
        var baleSize = SIMD3<Float>(1.2, 0.7, 0.7)
        var reduceMotion = false
        private var quantity = -1
        private var spoiledQuantity = 0
        private let anchor = AnchorEntity(world: .zero)
        private let stack = Entity()
        private let trough = Entity()
        private var troughBounds = (min: SIMD3<Float>(-1.6, 0, -0.9), max: SIMD3<Float>(1.6, 1, 0.9))
        private let camera = PerspectiveCamera()
        private var bales: [Entity] = []

        func install(in view: ARView) {
            self.view = view
            anchor.addChild(stack)
            anchor.addChild(trough)
            installFallbackTrough()
            stack.position.y = 0.45
            camera.camera.fieldOfViewInDegrees = 35
            anchor.addChild(camera)
            let key = DirectionalLight()
            key.light.intensity = 1_600
            key.look(at: .zero, from: SIMD3(2, 4, 4), relativeTo: nil)
            anchor.addChild(key)
            let fill = DirectionalLight()
            fill.light.intensity = 650
            fill.look(at: .zero, from: SIMD3(-3, 2, -1), relativeTo: nil)
            anchor.addChild(fill)
            view.scene.addAnchor(anchor)
        }

        func setQuantity(_ count: Int, spoiled: Int) {
            let count = min(OSOCareRules.hayCapacity, max(0, count))
            let spoiled = min(count, max(0, spoiled))
            guard quantity != count || spoiledQuantity != spoiled else { return }
            let freshnessChanged = spoiledQuantity != spoiled
            quantity = count
            spoiledQuantity = spoiled
            if freshnessChanged, let template {
                for index in bales.indices {
                    let replacement = template.clone(recursive: true)
                    replacement.position = bales[index].position
                    if index < spoiled { tintSpoiled(replacement) }
                    bales[index].removeFromParent()
                    stack.addChild(replacement)
                    bales[index] = replacement
                }
            }
            reconcile()
        }

        private func tintSpoiled(_ entity: Entity) {
            if var model = entity.components[ModelComponent.self] {
                let material = SimpleMaterial(color: UIColor(red: 0.36, green: 0.35, blue: 0.23, alpha: 1), roughness: 1, isMetallic: false)
                model.materials = model.materials.map { _ in material }
                entity.components.set(model)
            }
            for child in entity.children { tintSpoiled(child) }
        }

        func reconcile() {
            guard let template else { return }
            stackingTask?.cancel()
            while bales.count > quantity { bales.removeLast().removeFromParent() }
            fitCamera()
            let target = quantity
            stackingTask = Task { @MainActor [weak self] in
                guard let self else { return }
                while self.bales.count < target, !Task.isCancelled {
                    let index = self.bales.count
                    let bale = template.clone(recursive: true)
                    if index < self.spoiledQuantity { self.tintSpoiled(bale) }
                    let destination = OSOHayStackLayout.position(index: index, baleSize: self.baleSize)
                    let animate = !self.reduceMotion && index >= max(0, target - 6)
                    bale.position = destination + SIMD3(0, animate ? self.baleSize.y * 0.65 : 0, 0)
                    self.stack.addChild(bale)
                    self.bales.append(bale)
                    if animate {
                        bale.move(
                            to: Transform(translation: destination), relativeTo: self.stack,
                            duration: 0.32, timingFunction: .easeOut)
                        do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
                    }
                }
            }
        }

        private func installFallbackTrough() {
            // Keeps the dining place usable if the USDZ cannot be loaded.
            let wood = SimpleMaterial(color: UIColor(red: 0.74, green: 0.47, blue: 0.22, alpha: 1), roughness: 0.8, isMetallic: false)
            let cream = SimpleMaterial(color: UIColor(red: 1, green: 0.94, blue: 0.82, alpha: 1), roughness: 0.6, isMetallic: false)
            func part(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ material: SimpleMaterial) {
                let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.06), materials: [material])
                entity.position = position
                trough.addChild(entity)
            }
            part([3, 0.16, 1.7], [0, 0.36, 0], cream)
            for side: Float in [-1, 1] {
                part([3.2, 0.4, 0.16], [0, 0.56, side * 0.85], wood)
                part([0.16, 0.4, 1.7], [side * 1.5, 0.56, 0], wood)
                for z: Float in [-0.7, 0.7] {
                    part([0.26, 0.3, 0.26], [side * 1.35, 0.15, z], wood)
                }
            }
        }

        func installTrough(_ asset: Entity) {
            let bounds = asset.visualBounds(relativeTo: nil)
            guard bounds.extents.x > 0 else { return }
            let scale: Float = 3.2 / bounds.extents.x
            asset.scale = SIMD3(repeating: scale)
            asset.position = SIMD3(-bounds.center.x * scale, -bounds.min.y * scale, -bounds.center.z * scale)
            for child in Array(trough.children) { child.removeFromParent() }
            trough.addChild(asset)
            let fitted = trough.visualBounds(relativeTo: anchor)
            troughBounds = (fitted.min, fitted.max)
            stack.position.y = fitted.extents.y * 0.52
            fitCamera()
        }

        func fitCamera() {
            guard let view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            // Keep an empty/full trough at the same world scale for ordinary harvests.
            // Larger inventories expand the camera bounds, without dropping any bales.
            let hay = OSOHayStackLayout.bounds(quantity: max(2, quantity), baleSize: baleSize)!
            let bounds = (min: simd_min(troughBounds.min, hay.min + stack.position),
                          max: simd_max(troughBounds.max, hay.max + stack.position))
            let center = (bounds.min + bounds.max) / 2
            let forward = simd_normalize(SIMD3<Float>(3, 2.4, 5))
            let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), forward))
            let up = simd_cross(forward, right)
            var halfWidth: Float = 0
            var halfHeight: Float = 0
            var halfDepth: Float = 0
            for x in [bounds.min.x, bounds.max.x] {
                for y in [bounds.min.y, bounds.max.y] {
                    for z in [bounds.min.z, bounds.max.z] {
                        let corner = SIMD3(x, y, z) - center
                        halfWidth = max(halfWidth, abs(simd_dot(corner, right)))
                        halfHeight = max(halfHeight, abs(simd_dot(corner, up)))
                        halfDepth = max(halfDepth, abs(simd_dot(corner, forward)))
                    }
                }
            }
            let tangent = tan(Float.pi * 35 / 360)
            let aspect = Float(view.bounds.width / view.bounds.height)
            let distance = max(halfHeight / tangent, halfWidth / (tangent * aspect)) * 1.08 + halfDepth
            camera.look(at: center, from: center + forward * max(1, distance), relativeTo: nil)
        }
    }
}
