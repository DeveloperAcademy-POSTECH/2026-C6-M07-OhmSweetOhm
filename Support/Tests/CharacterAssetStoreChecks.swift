import Foundation
import RealityKit

@main struct CharacterAssetStoreChecks {
    @MainActor static func main() async throws {
        var loads = 0
        let cache = CharacterAssetStore {
            loads += 1
            try await Task.sleep(for: .milliseconds(40))
            let model = Entity()
            model.name = "Yangpaka"
            let body = Entity()
            body.name = "body"
            body.position = [1, 2, 3]
            model.addChild(body)
            return model
        }
        precondition(cache.cachedInstance() == nil)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { await cache.preload() } }
        }
        precondition(loads == 1 && cache.isReady, "concurrent preload requests must decode only once")

        let first = try await cache.makeInstance()
        let second = cache.cachedInstance()!
        precondition(first !== second && first.children.first !== second.children.first)
        first.children.first!.position.x = 100
        first.children.first!.isEnabled = false
        first.scale = [4, 4, 4]
        precondition(second.children.first!.position.x == 1 && second.scale.x == 1)
        precondition(second.children.first!.isEnabled, "hiding original onboarding eyes must not hide another scene's eyes")
        let third = try await cache.makeInstance()
        precondition(third.children.first!.position.x == 1 && third.scale.x == 1)
        let homeScene = Entity()
        let refrigeratorScene = Entity()
        homeScene.addChild(first)
        refrigeratorScene.addChild(second)
        precondition(first.parent === homeScene && second.parent === refrigeratorScene)
        precondition(loads == 1, "navigation and clone mutation must not reload or alter the template")

        var retryLoads = 0
        enum TestFailure: Error { case expected }
        let retryCache = CharacterAssetStore {
            retryLoads += 1
            if retryLoads == 1 { throw TestFailure.expected }
            return Entity()
        }
        await retryCache.preload()
        precondition(!retryCache.isReady && retryCache.cachedInstance() == nil)
        _ = try await retryCache.makeInstance()
        _ = try await retryCache.makeInstance()
        precondition(retryCache.isReady && retryLoads == 2, "failed loads can retry; successful retry stays cached")

        var cancellationLoads = 0
        let cancellationCache = CharacterAssetStore {
            cancellationLoads += 1
            try await Task.sleep(for: .milliseconds(60))
            return Entity()
        }
        let waitingView = Task { await cancellationCache.preload() }
        while cancellationLoads == 0 { await Task.yield() }
        waitingView.cancel()
        _ = try await cancellationCache.makeInstance()
        await waitingView.value
        precondition(cancellationLoads == 1 && cancellationCache.isReady,
                     "a disappearing view must not cancel a shared asset load")
        print("PASS: one shared decode, independent recursive clones, reusable scene instances, retry and cancelled waiter")
    }
}
