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
