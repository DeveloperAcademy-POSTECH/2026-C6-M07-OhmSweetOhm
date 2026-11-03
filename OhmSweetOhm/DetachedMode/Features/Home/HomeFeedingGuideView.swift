import RealityKit
import SwiftUI

/// Re-renders only the garden's character above the dimming layer, preserving
/// the actual silhouette and camera rather than cutting a hole around it.
struct HomeFeedingGuideView: View {
    var showsSnackThought = false
    var onCharacterTapped: () -> Void
    @EnvironmentObject private var garden: HomeGardenStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spotlight: FeedingCharacterSpotlight?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(showsSnackThought ? 0.65 : 0.8)

                if let spotlight {
                    RealityView { content in
                        content.camera = .virtual
                        content.add(spotlight.root)
                        content.add(spotlight.camera)
                    }
                    .realityViewCameraControls(.none)
                    .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { _ in
                        onCharacterTapped()
                    })
                    .accessibilityLabel("양파카")
                    .accessibilityHint("누르면 간식 창고가 열려요")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default) { onCharacterTapped() }
                    .accessibilityIdentifier("home-feeding-guide-character")
                }

                if showsSnackThought {
                    SnackThoughtBubble(snack: .carrot)
                        .position(x: geometry.size.width * 0.76, y: geometry.size.height * 0.43)
                        .allowsHitTesting(false)
                }

                Text("아이폰에서도 양파카를\n터치해 간식을 줄 수 있어요")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: geometry.size.width - 32)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.24)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("home-feeding-guide-message")
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .task(id: geometry.size) {
                prepareSpotlight(size: geometry.size)
            }
            .task(id: garden.scene != nil) {
                prepareSpotlight(size: geometry.size)
            }
        }
        .accessibilityAddTraits(.isModal)
    }

    private func prepareSpotlight(size: CGSize) {
        guard let scene = garden.presentationScene ?? garden.scene else { return }
        scene.setActive(false, reduceMotion: reduceMotion)
        scene.fitCamera(to: size)
        spotlight = FeedingCharacterSpotlight(source: scene)
    }
}

@MainActor
private final class FeedingCharacterSpotlight {
    let root = Entity()
    let camera = PerspectiveCamera()

    init?(source: HomeGardenScene) {
        guard let character = source.root.findEntity(named: "garden-caretaker") else { return nil }
        let clone = character.clone(recursive: true)
        root.addChild(clone)
        camera.camera = source.camera.camera
        camera.transform = source.camera.transform
        for light in source.root.children where light is DirectionalLight {
            root.addChild(light.clone(recursive: true))
        }

        let bounds = clone.visualBounds(relativeTo: root)
        let hitTarget = Entity()
        hitTarget.name = "feeding-guide-character-hit-target"
        hitTarget.position = bounds.center
        hitTarget.components.set(CollisionComponent(shapes: [
            .generateBox(size: SIMD3(max(bounds.extents.x, 0.2), max(bounds.extents.y, 0.2), max(bounds.extents.z, 0.2)))
        ]))
        hitTarget.components.set(InputTargetComponent())
        root.addChild(hitTarget)
    }
}
