import SwiftUI

struct OSOHomeCharacterView: View {
    let activity: OSOHomeActivity

    var body: some View {
        VStack(spacing: 1) {
            OSOHomeCharacterRealityView(activity: activity)
                .frame(width: 124, height: 105)
                .allowsHitTesting(false)

            Text(activity.title)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.black.opacity(0.55), in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("양파카, \(activity.title)")
    }
}
