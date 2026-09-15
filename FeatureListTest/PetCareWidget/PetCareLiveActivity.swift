import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PetCareWidgetBundle: WidgetBundle {
    var body: some Widget {
        PetCareLiveActivity()
    }
}

struct PetCareLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetCareAttributes.self) { context in
            LockScreenPetCareView(context: context)
                .activityBackgroundTint(Color.black)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "featurelisttest://pet-care"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PetFaceView(size: 44)
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.message)
                            .font(.headline)
                        Text("\(context.attributes.petName)가 기다리고 있어요")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.mint)
                        .accessibilityLabel("앱에서 돌보기")
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Label("함께 있어 줘", systemImage: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text(context.state.startedAt, style: .timer)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                PetFaceView(size: 24)
            } compactTrailing: {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.mint)
            } minimal: {
                PetFaceView(size: 22)
            }
            .widgetURL(URL(string: "featurelisttest://pet-care"))
            .keylineTint(.mint)
        }
    }
}

private struct LockScreenPetCareView: View {
    let context: ActivityViewContext<PetCareAttributes>

    var body: some View {
        HStack(spacing: 12) {
            PetFaceView(size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(context.state.message)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("\(context.attributes.petName)가 기다리고 있어요")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer()

            Image(systemName: "arrow.right.circle.fill")
                .font(.title)
                .foregroundStyle(.mint)
                .accessibilityLabel("앱에서 돌보기")
        }
        .padding()
    }
}
