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
                    HStack(spacing: 12) {
                        LiveActivityPetImage(size: 48)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(context.state.message)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)

                            HStack(spacing: 5) {
                                Text("\(context.attributes.petName)가 기다린 지")
                                Text(context.state.startedAt, style: .timer)
                                    .monospacedDigit()
                                    .foregroundStyle(.orange)
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "arrow.right.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("앱에서 양파카 보기")
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            } compactLeading: {
                CompactPetFaceImage()
            } compactTrailing: {
                ZStack {
                    Circle()
                        .fill(.orange)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)
                .accessibilityLabel("앱에서 양파카 보기")
            } minimal: {
                LiveActivityPetImage(size: 22, fillsFrame: true)
            }
            .widgetURL(URL(string: "featurelisttest://pet-care"))
            .keylineTint(.orange)
        }
    }
}

private struct CompactPetFaceImage: View {
    @ViewBuilder
    var body: some View {
        if #available(iOSApplicationExtension 18.0, *) {
            Image(.sheepFaceCompact)
                .renderingMode(.original)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .widgetAccentedRenderingMode(.fullColor)
                .scaledToFit()
                .frame(width: 28, height: 28)
                .clipShape(Circle())
                .accessibilityLabel("양파카 얼굴")
        } else {
            petFace
                .accessibilityLabel("양파카 얼굴")
        }
    }

    private var petFace: some View {
        Image(.sheepFaceCompact)
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .scaledToFit()
            .frame(width: 28, height: 28)
            .clipShape(Circle())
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
                NotificationPetImage()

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

private struct NotificationPetImage: View {
    var body: some View {
        Image("SheepNotification")
            .resizable()
            .scaledToFit()
            .frame(width: 118, height: 86, alignment: .bottom)
            .accessibilityLabel("기다리는 양파카")
    }
}

private struct LiveActivityPetImage: View {
    let size: CGFloat
    var fillsFrame = false

    var body: some View {
        Image("sheep-live-activity")
            .resizable()
            .aspectRatio(contentMode: fillsFrame ? .fill : .fit)
            .frame(width: size, height: size)
            .clipShape(fillsFrame ? AnyShape(Circle()) : AnyShape(Rectangle()))
            .accessibilityLabel("양파카")
    }
}
