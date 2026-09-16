import SwiftUI
import SceneKit

/// Reuses the repository's standalone Sheep.usdz; no room or scenery is loaded.
struct RelationshipPetView: View {
    @State private var scene: SCNScene?
    @State private var failed = false

    var body: some View {
        Group {
            if let scene {
                SceneView(scene: scene, options: [.autoenablesDefaultLighting])
            } else if failed {
                Label("양 모델을 불러오지 못했어요", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView().tint(.gray)
            }
        }
        .task {
            guard scene == nil, !failed else { return }
            guard let url = Bundle.main.url(forResource: "Sheep", withExtension: "usdz"),
                  let loaded = try? SCNScene(url: url) else {
                failed = true
                return
            }
            loaded.background.contents = UIColor.clear
            let bounds = loaded.rootNode.boundingBox
            let center = SCNVector3((bounds.min.x + bounds.max.x) / 2,
                                    (bounds.min.y + bounds.max.y) / 2,
                                    (bounds.min.z + bounds.max.z) / 2)
            let size = max(bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y,
                           bounds.max.z - bounds.min.z, 0.01)
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.zNear = Double(size) / 100
            camera.camera?.zFar = Double(size) * 20
            camera.position = SCNVector3(center.x, center.y, center.z + size * 2.4)
            camera.look(at: center)
            loaded.rootNode.addChildNode(camera)
            scene = loaded
        }
        .accessibilityLabel("우리 양")
    }
}
