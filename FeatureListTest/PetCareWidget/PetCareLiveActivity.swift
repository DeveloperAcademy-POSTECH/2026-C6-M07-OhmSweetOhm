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

// MARK: - Pet Care Live Activity

struct PetCareLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetCareAttributes.self) { _ in
            LockScreenPetCareView()
                .activityBackgroundTint(Color(hex: 0xFB731A))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "featurelisttest://pet-care"))
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 0) {
                        Text("D+15")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: 0xFFA040))
                            .frame(width: 105, alignment: .leading)
                            .padding(.leading, 18)

                        DynamicIslandSheepView(width: 230)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(height: 64)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("D 플러스 15, 양파카가 관심을 보이고 있어요")
                }
            } compactLeading: {
                InterestedEyesView(width: 25)
            } compactTrailing: {
                HeartInterestView()
            } minimal: {
                InterestedEyesView(width: 22)
            }
            .widgetURL(URL(string: "featurelisttest://pet-care"))
            .keylineTint(Color(hex: 0xFB731A))
        }
    }
}

private struct InterestedEyesView: View {
    let width: CGFloat

    private var height: CGFloat {
        width * 130 / 332
    }

    var body: some View {
        Image("Eyes")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: width, height: height)
            .phaseAnimator([0, 1, 2, 3]) { content, phase in
                content
                    .scaleEffect(phase == 1 ? 1.04 : 1)
                    .offset(y: phase == 2 ? -1 : 0)
                    .rotationEffect(.degrees(phase == 3 ? -2 : 0))
            } animation: { phase in
                .easeInOut(duration: phase == 1 ? 0.16 : 0.42)
            }
            .accessibilityLabel("관심을 보이는 양파카의 눈")
    }
}

private struct HeartInterestView: View {
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color(hex: 0xFB731A))
            .phaseAnimator([0, 1]) { content, phase in
                content.scaleEffect(phase == 1 ? 1.12 : 1)
            } animation: { _ in
                .easeInOut(duration: 0.45)
            }
            .accessibilityLabel("양파카의 관심")
    }
}

private struct DynamicIslandSheepView: View {
    let width: CGFloat

    private var height: CGFloat {
        width * 242 / 870
    }

    var body: some View {
        Image("DynamicIslandSheep")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: width, height: height)
            .phaseAnimator([0, 1, 2]) { content, phase in
                content
                    .scaleEffect(phase == 1 ? 1.015 : 1)
                    .offset(y: phase == 2 ? -1 : 0)
            } animation: { _ in
                .easeInOut(duration: 0.5)
            }
            .accessibilityLabel("관심을 보이는 양파카")
    }
}

private struct LockScreenPetCareView: View {
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            interestGradient

            NotificationCenterSheepView(width: 288)
                .offset(x: 6, y: -1)

            Image("Carrot")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 84, height: 74)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 114)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("양파카가 관심을 보이고 있어요")
    }
}

private struct NotificationCenterSheepView: View {
    let width: CGFloat

    private var height: CGFloat {
        width * 228 / 576
    }

    var body: some View {
        Image("NotificationCenterSheep")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

private let interestGradient = LinearGradient(
    colors: [Color(hex: 0xFB731A), Color(hex: 0xFFA040)],
    startPoint: .leading,
    endPoint: .trailing
)

private extension Color {
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}