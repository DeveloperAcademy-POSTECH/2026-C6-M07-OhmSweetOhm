import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PetCareWidgetBundle: WidgetBundle {
    var body: some Widget {
        PetCareLiveActivity()
        WalkLiveActivity()
    }
}

struct PetCareLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetCareAttributes.self) { context in
            LockScreenPetCareView(context: context)
                .activityBackgroundTint(Color(red: 0.02, green: 0.08, blue: 0.20))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "featurelisttest://pet-care"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedDynamicIslandView(context: context)
                }
            } compactLeading: {
                LiveActivityPetImage(size: 24, fillsFrame: true)
            } compactTrailing: {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.mint)
            } minimal: {
                LiveActivityPetImage(size: 22, fillsFrame: true)
            }
            .widgetURL(URL(string: "featurelisttest://pet-care"))
            .keylineTint(.mint)
        }
    }
}

struct WalkLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            WalkLockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.03, green: 0.12, blue: 0.10))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(walkDeepLinkURL(for: context.state))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    WalkExpandedDynamicIslandView(context: context)
                }
            } compactLeading: {
                LiveActivityPetImage(size: 24, fillsFrame: true)
            } compactTrailing: {
                if context.state.isDiscovering {
                    Text("!!")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                } else {
                    Text("\(context.state.reactionProgress)/\(context.state.reactionTotal)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(context.state.needsAttention ? .orange : .mint)
                }
            } minimal: {
                Image(systemName: context.state.isDiscovering ? "exclamationmark" : "pawprint.fill")
                    .foregroundStyle(context.state.isDiscovering ? .orange : .mint)
            }
            .widgetURL(walkDeepLinkURL(for: context.state))
            .keylineTint(context.state.isDiscovering ? .orange : .mint)
        }
    }
}

private struct WalkExpandedDynamicIslandView: View {
    let context: ActivityViewContext<WalkActivityAttributes>

    var body: some View {
        HStack(spacing: 12) {
            LiveActivityPetImage(size: 66)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if context.state.isDiscovering {
                        Text("!!")
                            .font(.headline.bold())
                            .foregroundStyle(.orange)
                    }

                    Text(context.state.behaviorTitle)
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                }

                Text(context.state.message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)

                HStack(spacing: 12) {
                    Label {
                        Text(context.state.startedAt, style: .timer)
                    } icon: {
                        Image(systemName: "clock")
                    }

                    Label(
                        formattedWalkDistance(context.state.distance),
                        systemImage: "point.topleft.down.to.point.bottomright.curvepath"
                    )

                    Text("반응 \(context.state.reactionProgress)/\(context.state.reactionTotal)")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.72))

                if let actionTitle = context.state.actionTitle {
                    Label(actionTitle, systemImage: "hand.tap.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

private struct WalkLockScreenView: View {
    let context: ActivityViewContext<WalkActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            LiveActivityPetImage(size: 76)

            VStack(alignment: .leading, spacing: 5) {
                Text(context.state.isDiscovering ? "양파카가 뭔가 발견했어요!" : "양파카와 산책 중")
                    .font(.headline.bold())
                    .foregroundStyle(.white)

                Text(context.state.behaviorTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(context.state.isDiscovering ? .orange : .mint)

                Text(context.state.message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.76))
                    .lineLimit(2)

                HStack(spacing: 12) {
                    Text(context.state.startedAt, style: .timer)
                    Text(formattedWalkDistance(context.state.distance))
                    Text("반응 \(context.state.reactionProgress)/\(context.state.reactionTotal)")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))

                if let actionTitle = context.state.actionTitle {
                    Label("\(actionTitle) · 눌러서 반응하기", systemImage: "hand.tap.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .widgetURL(walkDeepLinkURL(for: context.state))
        .accessibilityElement(children: .combine)
    }
}

private func walkDeepLinkURL(
    for state: WalkActivityAttributes.ContentState
) -> URL? {
    let source = state.needsAttention ? "liveActivity" : "open"
    return URL(string: "featurelisttest://walk?action=\(source)")
}

private func formattedWalkDistance(_ distance: Double) -> String {
    if distance >= 1_000 {
        return String(format: "%.1f km", distance / 1_000)
    }
    return String(format: "%.0f m", distance)
}

private struct ExpandedDynamicIslandView: View {
    let context: ActivityViewContext<PetCareAttributes>

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(context.attributes.petName)가 기다린 지")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))

                Text(context.state.startedAt, style: .timer)
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())

                Text(context.state.message)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack(alignment: .topTrailing) {
                LiveActivityPetImage(size: 76)

                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(.pink)
                    .offset(x: 2, y: -2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.06, blue: 0.16),
                    Color(red: 0.02, green: 0.25, blue: 0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct LockScreenPetCareView: View {
    let context: ActivityViewContext<PetCareAttributes>

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(context.attributes.petName)가 많이 보고\n싶어 해요!")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(context.state.message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(red: 0.67, green: 0.75, blue: 1.0))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack(alignment: .topTrailing) {
                LiveActivityPetImage(size: 88)

                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .offset(x: 3, y: -3)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.05, blue: 0.14),
                    Color(red: 0.02, green: 0.28, blue: 0.95)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .accessibilityElement(children: .combine)
    }
}

private struct LiveActivityPetImage: View {
    let size: CGFloat
    var fillsFrame = false

    var body: some View {
        Image("SheepLiveActivity")
            .resizable()
            .aspectRatio(contentMode: fillsFrame ? .fill : .fit)
            .frame(width: size, height: size)
            .clipShape(fillsFrame ? AnyShape(Circle()) : AnyShape(Rectangle()))
            .accessibilityLabel("양파카")
    }
}
