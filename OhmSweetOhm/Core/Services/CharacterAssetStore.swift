import Combine
import Foundation
import RealityKit

/// Keeps the decoded USDZ for this app run. Scene instances share its resources,
/// while their transforms, skeleton poses and scene ownership stay independent.
@MainActor
final class CharacterAssetStore: ObservableObject {
    @Published private(set) var isReady = false
    private var prototype: Entity?
    private var loadingTask: Task<Entity, Error>?
    private let loader: @MainActor () async throws -> Entity

    enum LoadError: Error { case missingModel }

    init(loader: @escaping @MainActor () async throws -> Entity = CharacterAssetStore.loadBundledModel) {
        self.loader = loader
    }

    /// A failure must not trap the user on the splash. The character view offers retry.
    func preload() async {
        _ = try? await loadPrototype()
    }

    func cachedInstance() -> Entity? {
        prototype?.clone(recursive: true)
    }

    func makeInstance() async throws -> Entity {
        let prototype = try await loadPrototype()
        return prototype.clone(recursive: true)
    }

    private func loadPrototype() async throws -> Entity {
        if let prototype { return prototype }
        // All callers await the same request, including views opened during preload.
        if let loadingTask { return try await loadingTask.value }

        let loader = loader
        let task = Task { try await loader() }
        loadingTask = task
        do {
            let model = try await task.value
            prototype = model
            isReady = true
            loadingTask = nil
            return model
        } catch {
            loadingTask = nil
            throw error
        }
    }

    private static func loadBundledModel() async throws -> Entity {
        guard let url = Bundle.main.url(forResource: "Yangpaka", withExtension: "usdz") else {
            throw LoadError.missingModel
        }
        return try await Entity(contentsOf: url)
    }
}
