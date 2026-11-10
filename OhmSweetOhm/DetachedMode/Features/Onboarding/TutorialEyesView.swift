import SwiftUI

/// The attached screen's eye animation, with its own presentation lifecycle.
struct TutorialEyesView: View {
    @StateObject private var presentation = EmotionPresentationController()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasWokenUp = false

    var body: some View {
        AnimatedEyesView(presentationController: presentation)
            .task(id: scenePhase) {
                guard scenePhase == .active else {
                    presentation.stop(reason: "tutorial_inactive")
                    return
                }
                presentation.start(reducesMotion: reduceMotion)
                if !hasWokenUp {
                    hasWokenUp = true
                    presentation.presentWakeUp()
                }
            }
            .onDisappear { presentation.stop(reason: "tutorial_finished") }
    }
}
