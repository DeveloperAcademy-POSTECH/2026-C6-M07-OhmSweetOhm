import Foundation
import RealityKit

@main struct OptimizedModelChecks {
    @MainActor static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "usdz" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        precondition(files.count == 15, "Validate all active assets")
        for file in files {
            try await check(file)
        }
        print("PASS: all optimized USDZ files load in RealityKit, including the animated rig")
    }

    @MainActor static func check(_ file: URL) async throws {
        let entity = try await Entity(contentsOf: file)
        let bounds = entity.visualBounds(relativeTo: nil)
        precondition(bounds.extents.x.isFinite && bounds.extents.y > 0)
        if file.lastPathComponent == "Yangpaka.usdz" {
            var rigs: [ModelEntity] = []
            func collect(_ node: Entity) {
                if let model = node as? ModelEntity, !model.jointNames.isEmpty { rigs.append(model) }
                for child in node.children { collect(child) }
            }
            collect(entity)
            let rig = rigs.first { $0.jointNames.contains { $0.hasSuffix("/arm_R") } }!
            var pose = rig.jointTransforms
            let index = rig.jointNames.firstIndex { $0.hasSuffix("/arm_R") }!
            pose[index].rotation *= simd_quatf(angle: -0.75, axis: [1, 0, 0])
            rig.jointTransforms = pose
            precondition(rig.jointTransforms.count == rig.jointNames.count)
        }
        print("Loaded \(file.lastPathComponent)")
    }
}
