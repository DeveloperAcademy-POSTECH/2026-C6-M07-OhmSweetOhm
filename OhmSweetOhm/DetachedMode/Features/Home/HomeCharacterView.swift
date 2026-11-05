import RealityKit
import SwiftUI

struct HomeCharacterView: View {
    var runsInCircle = true
    var onFeed: ((UUID) -> Bool)? = nil
    var feedingTrigger = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorativeScenesPaused) private var decorativeScenesPaused
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    @State private var runner: HomeCharacterRunner?
    @State private var failedToLoad = false
    @State private var isVisible = false

    var body: some View {
        Group {
            if let runner {
                RealityView { content in
                    content.camera = .virtual
                    content.add(runner.root)
                    content.add(runner.camera)
                    runner.start(in: content)
                } update: { _ in
                    runner.setSceneActive(isVisible && scenePhase == .active && !decorativeScenesPaused)
                    runner.setAnimationEnabled(runsInCircle && isVisible && scenePhase == .active && !reduceMotion && !decorativeScenesPaused)
                    runner.reactToFeeding(trigger: feedingTrigger, reduceMotion: reduceMotion)
                }
                .realityViewCameraControls(.none)
                .overlay {
                    if let onFeed {
                        GeometryReader { geometry in
                            CharacterFeedingDropTarget { id in
                                guard isVisible, scenePhase == .active else { return false }
                                return onFeed(id)
                            }
                            .frame(width: geometry.size.width * 0.62, height: geometry.size.height * 0.80)
                            .position(x: geometry.size.width / 2, y: geometry.size.height * 0.55)
                        }
                    }
                }
                .accessibilityLabel("양파카 3D 캐릭터")
                .accessibilityValue(!runsInCircle || reduceMotion ? "가만히 서 있어요" : "통통 뛰며 원을 따라 달리고 있어요")
            } else if failedToLoad {
                ContentUnavailableView {
                    Label("캐릭터를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("다시 시도") {
                        Task { await loadCharacter() }
                    }
                }
            } else if characterAssets.isReady {
                Color.clear
            } else {
                ProgressView("양파카를 불러오는 중")
            }
        }
        .task { await loadCharacter() }
        .onAppear {
            isVisible = true
            attachCachedCharacterIfNeeded()
        }
        .onDisappear {
            isVisible = false
            // Keep the scene subscription so returning from another screen resumes the run.
            runner?.setAnimationEnabled(false)
            runner?.setSceneActive(false)
        }
    }

    private func loadCharacter() async {
        guard runner == nil else { return }
        failedToLoad = false

        do {
            let model = try await characterAssets.makeInstance()
            guard !Task.isCancelled else { return }
            runner = HomeCharacterRunner(model: model, runsInCircle: runsInCircle)
        } catch {
            guard !Task.isCancelled else { return }
            failedToLoad = true
        }
    }

    private func attachCachedCharacterIfNeeded() {
        guard runner == nil, let model = characterAssets.cachedInstance() else { return }
        runner = HomeCharacterRunner(model: model, runsInCircle: runsInCircle)
        failedToLoad = false
    }
}

private struct CharacterFeedingDropTarget: View {
    var feed: (UUID) -> Bool

    var body: some View {
        Color.clear
            .contentShape(RoundedRectangle(cornerRadius: 40))
            .dropDestination(for: String.self) { items, _ in
                guard items.count == 1, let item = items.first, let id = UUID(uuidString: item) else { return false }
                return feed(id)
            }
            .accessibilityHidden(true)
    }
}
