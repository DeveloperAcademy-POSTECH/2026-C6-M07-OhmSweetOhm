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

// MARK: - Walk Live Activity

struct WalkLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            WalkLockScreenView(context: context)
                .activityBackgroundTint(
                    Color(red: 0.03, green: 0.12, blue: 0.10)
                )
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
                            : compactYangpacaScale(
                                context.state.separationDistance
                            )
                    )
                    .overlay {
                        if context.state.isDiscovering {
                            Circle()
                                .stroke(.orange, lineWidth: 2)
                        }
                    }
                    .shadow(
                        color: context.state.isDiscovering
                            ? .orange.opacity(0.8)
                            : .clear,
                        radius: 4
                    )
                    .animation(
                        .easeInOut(duration: 0.6),
                        value: context.state.isDiscovering
                    )
                    .animation(
                        .easeInOut(duration: 0.8),
                        value: context.state.separationDistance
                    )

            } compactTrailing: {
                if context.state.isDiscovering {
                    Text("!!")
                        .font(.headline.bold())
                        .foregroundStyle(.orange)
                        .transition(
                            .scale.combined(with: .opacity)
                        )
                } else {
                    Text(
                        formattedYangpacaDistance(
                            context.state.separationDistance
                        )
                    )
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(.mint)
                    .contentTransition(.numericText())
                }

            } minimal: {
                LiveActivityPetImage(size: 22, fillsFrame: true)
                    .scaleEffect(
                        context.state.isDiscovering
                            ? 1
                            : compactYangpacaScale(
                                context.state.separationDistance
                            )
                    )
                    .overlay {
                        if context.state.isDiscovering {
                            Circle()
                                .stroke(.orange, lineWidth: 2)
                        }
                    }
                    .shadow(
                        color: context.state.isDiscovering
                            ? .orange.opacity(0.8)
                            : .clear,
                        radius: 4
                    )
                    .animation(
                        .easeInOut(duration: 0.6),
                        value: context.state.isDiscovering
                    )
                    .animation(
                        .easeInOut(duration: 0.8),
                        value: context.state.separationDistance
                    )
            }
            .widgetURL(walkDeepLinkURL(for: context.state))
            .keylineTint(
                context.state.isDiscovering ? .orange : .mint
            )
        }
    }
}

// MARK: - Walk Expanded Dynamic Island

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
                .transition(
                    .scale(scale: 0.92)
                        .combined(with: .opacity)
                )
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(
                        alignment: .firstTextBaseline,
                        spacing: 8
                    ) {
                        Text("양파카와 산책 중")
                            .font(.headline.bold())
                            .foregroundStyle(.white)

                        Spacer(minLength: 4)

                        Text(
                            "나와의 거리 \(formattedYangpacaDistance(context.state.separationDistance))"
                        )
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
        .animation(
            .easeOut(duration: 0.6),
            value: context.state.isDiscovering
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Walk Lock Screen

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
                .transition(
                    .scale(scale: 0.92)
                        .combined(with: .opacity)
                )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(
                        alignment: .firstTextBaseline,
                        spacing: 8
                    ) {
                        Text("양파카와 산책 중")
                            .font(.headline.bold())
                            .foregroundStyle(.white)

                        Spacer(minLength: 4)

                        Text(
                            "나와의 거리 \(formattedYangpacaDistance(context.state.separationDistance))"
                        )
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
        .animation(
            .easeOut(duration: 0.6),
            value: context.state.isDiscovering
        )
        .widgetURL(walkDeepLinkURL(for: context.state))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Discovery Scene

private struct YangpacaDiscoveryScene: View {
    let height: CGFloat
    let petSize: CGFloat
    let titleFont: Font

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(
                alignment: .firstTextBaseline,
                spacing: 8
            ) {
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
                    .frame(
                        width: petSize * 1.15,
                        height: petSize * 1.15
                    )

                Circle()
                    .stroke(
                        Color.orange.opacity(0.55),
                        lineWidth: 2
                    )
                    .frame(
                        width: petSize * 1.32,
                        height: petSize * 1.32
                    )

                LiveActivityPetImage(size: petSize)
                    .shadow(
                        color: .orange.opacity(0.65),
                        radius: 7
                    )
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: 12,
                    style: .continuous
                )
            )
        }
    }
}

// MARK: - Distance Scene

private struct YangpacaDistanceScene: View {
    let distance: Double
    let height: CGFloat
    let nearPetSize: CGFloat
    let farPetSize: CGFloat

    private let footprintCount = 6

    var body: some View {
        GeometryReader { proxy in
            let progress = yangpacaDistanceProgress(distance)

            let currentPetSize =
                nearPetSize
                + (farPetSize - nearPetSize) * progress

            let startX = nearPetSize / 2

            let endX = max(
                startX,
                proxy.size.width - farPetSize / 2
            )

            let petX =
                startX
                + (endX - startX) * progress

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

                ForEach(
                    0..<footprintCount,
                    id: \.self
                ) { index in

                    let footprintProgress =
                        CGFloat(index + 1)
                        / CGFloat(footprintCount + 1)

                    let footprintX =
                        startX
                        + (endX - startX)
                        * footprintProgress

                    let isVisible =
                        progress > footprintProgress

                    YangpacaFootprint()
                        .rotationEffect(
                            .degrees(
                                index.isMultiple(of: 2)
                                    ? -10
                                    : 10
                            )
                        )
                        .position(
                            x: footprintX,
                            y: proxy.size.height
                                - 7
                                - CGFloat(index % 2) * 3
                        )
                        .opacity(
                            isVisible ? 0.28 : 0
                        )
                        .scaleEffect(
                            0.72
                            + footprintProgress * 0.28
                        )
                }

                LiveActivityPetImage(
                    size: currentPetSize
                )
                .position(
                    x: petX,
                    y: proxy.size.height
                        - currentPetSize / 2
                )
                .shadow(
                    color: .black.opacity(0.28),
                    radius: 4,
                    y: 3
                )
            }
            .clipShape(
                RoundedRectangle(
                    cornerRadius: 12,
                    style: .continuous
                )
            )
            .animation(
                .easeInOut(duration: 0.85),
                value: distance
            )
        }
        .frame(height: height)
    }
}

// MARK: - Footprint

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

// MARK: - Walk Helpers

private func walkDeepLinkURL(
    for state: WalkActivityAttributes.ContentState
) -> URL? {
    let source =
        state.needsAttention
        ? "liveActivity"
        : "open"

    return URL(
        string: "featurelisttest://walk?action=\(source)"
    )
}

private func formattedYangpacaDistance(
    _ distance: Double
) -> String {
    "\(Int(max(0, distance).rounded()))m"
}

private func yangpacaDistanceProgress(
    _ distance: Double
) -> CGFloat {
    CGFloat(
        min(max(distance, 0), 30) / 30
    )
}

private func compactYangpacaScale(
    _ distance: Double
) -> CGFloat {
    1
    - yangpacaDistanceProgress(distance)
    * 0.35
}

// MARK: - Pet Care Supporting Views

private struct CompactPetFaceImage: View {
    @ViewBuilder
    var body: some View {
        if #available(
            iOSApplicationExtension 18.0,
            *
        ) {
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
            VStack(
                alignment: .leading,
                spacing: 6
            ) {
                Text(
                    "\(context.attributes.petName)가 많이 보고\n싶어 해요!"
                )
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )

                Text(context.state.message)
                    .font(
                        .subheadline.weight(.semibold)
                    )
                    .foregroundStyle(
                        Color(
                            red: 0.67,
                            green: 0.75,
                            blue: 1.0
                        )
                    )
            }
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )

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
                    Color(
                        red: 0.01,
                        green: 0.05,
                        blue: 0.14
                    ),
                    Color(
                        red: 0.02,
                        green: 0.28,
                        blue: 0.95
                    )
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .accessibilityElement(
            children: .combine
        )
    }
}

private struct NotificationPetImage: View {
    var body: some View {
        Image("SheepNotification")
            .resizable()
            .scaledToFit()
            .frame(
                width: 118,
                height: 86,
                alignment: .bottom
            )
            .accessibilityLabel(
                "기다리는 양파카"
            )
    }
}

// MARK: - Shared Pet Image

private struct LiveActivityPetImage: View {
    let size: CGFloat
    var fillsFrame = false

    var body: some View {
        Image("sheep-live-activity")
            .resizable()
            .aspectRatio(
                contentMode:
                    fillsFrame
                    ? .fill
                    : .fit
            )
            .frame(
                width: size,
                height: size
            )
            .clipShape(
                fillsFrame
                ? AnyShape(Circle())
                : AnyShape(Rectangle())
            )
            .accessibilityLabel("양파카")
    }
}