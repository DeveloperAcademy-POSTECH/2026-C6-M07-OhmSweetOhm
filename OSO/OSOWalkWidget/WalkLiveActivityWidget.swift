import ActivityKit
import SwiftUI
import WidgetKit

struct WalkLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            lockScreenView(context: context)
                .activityBackgroundTint(Color(red: 1.0, green: 0.97, blue: 0.82))
                .activitySystemActionForegroundColor(Color(red: 0.18, green: 0.38, blue: 0.25))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("🐑")
                        .font(.title)
                        .accessibilityLabel(context.attributes.petName)
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text("🐑 산책 중")
                            .font(.headline.weight(.bold))
                        Text("함께 걷는 중이에요")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.startDate, style: .timer)
                        .font(.headline.monospacedDigit().weight(.bold))
                        .multilineTextAlignment(.trailing)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    Label("발맞춰 걷는 시간이 쌓이고 있어요", systemImage: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 0.31, green: 0.62, blue: 0.34))
                }
            } compactLeading: {
                Text("🐑")
                    .accessibilityLabel(context.attributes.petName)
            } compactTrailing: {
                Text(context.attributes.startDate, style: .timer)
                    .font(.caption.monospacedDigit().weight(.bold))
                    .frame(width: 48)
            } minimal: {
                Text("🐑")
                    .accessibilityLabel("\(context.attributes.petName) 산책 중")
            }
            .keylineTint(Color(red: 0.31, green: 0.62, blue: 0.34))
        }
    }

    private func lockScreenView(
        context: ActivityViewContext<WalkActivityAttributes>
    ) -> some View {
        HStack(spacing: 13) {
            Text("🐑")
                .font(.system(size: 39))
                .frame(width: 56, height: 56)
                .background(.white.opacity(0.72), in: Circle())
                .accessibilityLabel(context.attributes.petName)

            VStack(alignment: .leading, spacing: 3) {
                Text("같이 산책 중")
                    .font(.headline.weight(.bold))
                Text("함께 걷는 중이에요")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(context.attributes.startDate, style: .timer)
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundStyle(Color(red: 0.18, green: 0.38, blue: 0.25))
        }
        .padding(14)
    }
}
