import ActivityKit
import SwiftUI

struct PetCareAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var message: String
        var startedAt: Date
    }

    var petName: String
}

struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var behaviorTitle: String
        var message: String
        var startedAt: Date
        var distance: Double
        var separationDistance: Double
        var isDiscovering: Bool
        var reactionProgress: Int
        var reactionTotal: Int
        var needsAttention: Bool
        var actionTitle: String?
    }

    var petName: String
}

struct PetFaceView: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.95, green: 0.94, blue: 0.88))

            Circle()
                .fill(Color(red: 0.28, green: 0.24, blue: 0.20))
                .frame(width: size * 0.55, height: size * 0.58)

            HStack(spacing: size * 0.13) {
                Circle()
                Circle()
            }
            .foregroundStyle(.white)
            .frame(width: size * 0.29, height: size * 0.11)
            .offset(y: -size * 0.05)

            Circle()
                .fill(.black)
                .frame(width: size * 0.08, height: size * 0.08)
                .offset(y: size * 0.12)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("양 얼굴")
    }
}
