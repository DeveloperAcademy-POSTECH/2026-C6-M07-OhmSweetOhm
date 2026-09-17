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

// MARK: - Walk Live Activity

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
                    .scaleEffect(
                        context.state.isDiscovering
                            ? 1
                            : compactYangpacaScale(context.state.separationDistance)
                    )
                    .overlay {
                        if context.state.isDiscovering {
                            Circle()
                                .stroke(.orange, lineWidth: 2)
                        }
                    }
                    .shadow(
                        color: context.state.isDiscovering ? .orange.opacity(0.8) : .clear,
                        radius: 4
                    )
                    .animation(.easeInOut(duration: 0.6), value: context.state.isDiscovering)
                    .animation(.easeInOut(duration: 0.8), value: context.state.separationDistance)
            } compactTrailing: {
                if context.state.isDiscovering {
                    Text("!!")
                        .font(.headline.bold())
                        .foregroundStyle(.orange)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text(formattedYangpacaDistance(context.state.separationDistance))
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(.mint)
                        .contentTransition(.numericText())
                }
            } minimal: {
                LiveActivityPetImage(size: 22, fillsFrame: true)
                    .scaleEffect(
                        context.state.isDiscovering
                            ? 1
                            : compactYangpacaScale(context.state.separationDistance)
                    )
                    .overlay {
                        if context.state.isDiscovering {
                            Circle()
                                .stroke(.orange, lineWidth: 2)
                        }
                    }
                    .shadow(
                        color: context.state.isDiscovering ? .orange.opacity(0.8) : .clear,
                        radius: 4
                    )
                    .animation(.easeInOut(duration: 0.6), value: context.state.isDiscovering)
                    .animation(.easeInOut(duration: 0.8), value: context.state.separationDistance)
            }
            .widgetURL(walkDeepLinkURL(for: context.state))
            .keylineTint(context.state.isDiscovering ? .orange : .mint)
        }
    }
}

private struct WalkExpandedDynamicIslandView: View {
    let context: ActivityViewContext<WalkActivityAttributes>

    var body: some View {
        Group {
            if context.state.isDiscovering {
                YangpacaDiscoveryScene(
                    height: 52,
                    petSize: 48,
                    titleFont: .headline
                )
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("양파카와 산책 중")
                            .font(.headline.bold())
                            .foregroundStyle(.white)

                        Spacer(minLength: 4)

                        Text("나와의 거리 \(formattedYangpacaDistance(context.state.separationDistance))")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.mint)
                            .contentTransition(.numericText())
                    }

                    YangpacaDistanceScene(
                        distance: context.state.separationDistance,
                        height: 52,
                        nearPetSize: 52,
                        farPetSize: 20
                    )
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .animation(.easeOut(duration: 0.6), value: context.state.isDiscovering)
        .accessibilityElement(children: .combine)
    }
}

private struct WalkLockScreenView: View {
    let context: ActivityViewContext<WalkActivityAttributes>

    var body: some View {
        Group {
            if context.state.isDiscovering {
                YangpacaDiscoveryScene(
                    height: 72,
                    petSize: 66,
                    titleFont: .headline
                )
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("양파카와 산책 중")
                            .font(.headline.bold())
                            .foregroundStyle(.white)

                        Spacer(minLength: 4)

                        Text("나와의 거리 \(formattedYangpacaDistance(context.state.separationDistance))")
                            .font(.subheadline.bold().monospacedDigit())
                            .foregroundStyle(.mint)
                            .contentTransition(.numericText())
                    }

                    YangpacaDistanceScene(
                        distance: context.state.separationDistance,
                        height: 72,
                        nearPetSize: 72,
                        farPetSize: 22
                    )
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .animation(.easeOut(duration: 0.6), value: context.state.isDiscovering)
        .widgetURL(walkDeepLinkURL(for: context.state))
        .accessibilityElement(children: .combine)
    }
}

private struct YangpacaDiscoveryScene: View {
    let height: CGFloat
    let petSize: CGFloat
    let titleFont: Font

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("양파카가 뭔가 발견했어요!")
                    .font(titleFont.bold())
                    .foregroundStyle(.white)

                Spacer(minLength: 4)

                Text("!!")
                    .font(.headline.bold())
                    .foregroundStyle(.orange)
            }

            ZStack {
                LinearGradient(
                    colors: [
                        Color.orange.opacity(0.24),
                        Color.orange.opacity(0.08),
                        Color.clear
                    ],
                    startPoint: .center,
                    endPoint: .trailing
                )

                Circle()
                    .fill(Color.orange.opacity(0.16))
                    .frame(width: petSize * 1.15, height: petSize * 1.15)

                Circle()
                    .stroke(Color.orange.opacity(0.55), lineWidth: 2)
                    .frame(width: petSize * 1.32, height: petSize * 1.32)

                LiveActivityPetImage(size: petSize)
                    .shadow(color: .orange.opacity(0.65), radius: 7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct YangpacaDistanceScene: View {
    let distance: Double
    let height: CGFloat
    let nearPetSize: CGFloat
    let farPetSize: CGFloat

    private let footprintCount = 6

    var body: some View {
        GeometryReader { proxy in
            let progress = yangpacaDistanceProgress(distance)
            let currentPetSize = nearPetSize + (farPetSize - nearPetSize) * progress
            let startX = nearPetSize / 2
            let endX = max(startX, proxy.size.width - farPetSize / 2)
            let petX = startX + (endX - startX) * progress

            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [
                        Color.mint.opacity(0.11),
                        Color.mint.opacity(0.025),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                ForEach(0..<footprintCount, id: \.self) { index in
                    let footprintProgress = CGFloat(index + 1) / CGFloat(footprintCount + 1)
                    let footprintX = startX + (endX - startX) * footprintProgress
                    let isVisible = progress > footprintProgress

                    YangpacaFootprint()
                        .rotationEffect(.degrees(index.isMultiple(of: 2) ? -10 : 10))
                        .position(
                            x: footprintX,
                            y: proxy.size.height - 7 - CGFloat(index % 2) * 3
                        )
                        .opacity(isVisible ? 0.28 : 0)
                        .scaleEffect(0.72 + footprintProgress * 0.28)
                }

                LiveActivityPetImage(size: currentPetSize)
                    .position(
                        x: petX,
                        y: proxy.size.height - currentPetSize / 2
                    )
                    .shadow(color: .black.opacity(0.28), radius: 4, y: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.easeInOut(duration: 0.85), value: distance)
        }
        .frame(height: height)
    }
}

private struct YangpacaFootprint: View {
    var body: some View {
        HStack(spacing: 2) {
            Capsule()
            Capsule()
        }
        .foregroundStyle(.mint)
        .frame(width: 10, height: 5)
    }
}

private func walkDeepLinkURL(
    for state: WalkActivityAttributes.ContentState
) -> URL? {
    let source = state.needsAttention ? "liveActivity" : "open"
    return URL(string: "featurelisttest://walk?action=\(source)")
}

private func formattedYangpacaDistance(_ distance: Double) -> String {
    "\(Int(max(0, distance).rounded()))m"
}

private func yangpacaDistanceProgress(_ distance: Double) -> CGFloat {
    CGFloat(min(max(distance, 0), 30) / 30)
}

private func compactYangpacaScale(_ distance: Double) -> CGFloat {
    1 - yangpacaDistanceProgress(distance) * 0.35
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
