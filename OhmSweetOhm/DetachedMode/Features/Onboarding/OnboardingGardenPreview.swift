import SwiftUI

struct OnboardingGardenPreview: View {
    let elapsed: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Image("HomeSkyWallBackground").resizable().scaledToFill().clipped()
            CharacterGIFView(reduceMotion: reduceMotion, isPlaying: true)
        }.accessibilityLabel("양파카와 함께 만든 기억")
    }
}
