import ActivityKit
import ImageIO
import SwiftUI
import WidgetKit

struct OSOWalkLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OSOWalkActivityAttributes.self) { context in
            OSOWalkLiveActivityLockScreenView(context: context)
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(OSOColors.Text.onColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    OSOWalkDynamicIslandExpandedView(context: context)
                }
            } compactLeading: {
                OSOWalkCompactLeadingView(context: context)
            } compactTrailing: {
                OSOWalkCompactTrailingView(context: context)
            } minimal: {
                OSOWalkPawIcon(size: 36)
            }
            .keylineTint(OSOColors.Orange.main)
            .contentMargins(.all, 0, for: .expanded)
        }
    }
}

private struct OSOWalkCompactLeadingView: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    @ViewBuilder
    var body: some View {
        if context.state.isItemDiscoveryPresented,
           let material = context.state.latestDiscoveredMaterial {
            Image(material.dynamicIslandYampacaAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 37)
                .accessibilityHidden(true)
        } else {
            OSOWalkPawIcon(size: 28)
        }
    }
}

private struct OSOWalkCompactTrailingView: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    @ViewBuilder
    var body: some View {
        if context.state.isItemDiscoveryPresented,
           let material = context.state.latestDiscoveredMaterial {
            Image(material.dynamicIslandMaterialAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 37, height: 37)
                .accessibilityHidden(true)
        } else {
            EmptyView()
        }
    }
}

private extension OSOWalkActivityMaterial {
    var dynamicIslandYampacaAssetName: String {
        switch self {
        case .water:
            "DynamicIslandYampacaWater"
        case .sand:
            "DynamicIslandYampacaSand"
        case .stone:
            "DynamicIslandYampacaRock"
        case .branch:
            "DynamicIslandYampacaBranch"
        }
    }

    var dynamicIslandMaterialAssetName: String {
        switch self {
        case .water:
            "WalkMaterialWater"
        case .sand:
            "WalkMaterialSand"
        case .stone:
            "WalkMaterialStone"
        case .branch:
            "WalkMaterialBranch"
        }
    }
}

private struct OSOWalkDynamicIslandExpandedView: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    @ViewBuilder
    var body: some View {
        if context.state.isItemDiscoveryPresented {
            OSOWalkExpandedDiscoveryView(context: context)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            HStack(spacing: 12) {
                OSOWalkAssetSlot()

                OSOWalkLiveActivityContent(context: context)
                    .offset(y: -47)

                Spacer(minLength: 0)
            }
            // 다이나믹 아일랜드 사이즈 조절
            .frame(width: 230, height: 200)
            .offset(x: 50)
        }
    }
}

private struct OSOWalkExpandedDiscoveryView: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                OSOWalkDiscoveryElapsedTime(context: context)
                    .layoutPriority(1)

                Spacer(minLength: 8)

                Text(context.state.itemDiscoveryMessage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OSOColors.Orange.main)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: 104, alignment: .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .bottom, spacing: 8) {
                OSOWalkYampacaWalkImage()
                    .frame(width: 64, height: 42, alignment: .bottomLeading)

                Spacer(minLength: 8)

                OSOWalkDiscoveredMaterialsView(
                    materials: context.state.discoveredMaterials
                )
                .fixedSize(horizontal: true, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 7)
        .padding(.bottom, 6)
        .frame(width: 230, height: 84)
    }
}

private struct OSOWalkYampacaWalkImage: View {
    private var firstFrame: CGImage? {
        guard let imageURL = Bundle.main.url(
            forResource: "yangpaca-walk",
            withExtension: "gif"
        ),
        let imageSource = CGImageSourceCreateWithURL(imageURL as CFURL, nil)
        else {
            return nil
        }

        return CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
    }

    @ViewBuilder
    var body: some View {
        if let firstFrame {
            Image(decorative: firstFrame, scale: 1, orientation: .up)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

private struct OSOWalkDiscoveryElapsedTime: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        HStack(spacing: 3) {
            Text("산책 중")

            Text(
                timerInterval: context.attributes.startedAt...Date.distantFuture,
                countsDown: false,
                showsHours: false
            )
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(OSOColors.Orange.main)
        .lineLimit(1)
        //.fixedSize(horizontal: true, vertical: false)
        //.offset(x: 40)
    }
}

private struct OSOWalkDiscoveredMaterialsView: View {
    let materials: [OSOWalkActivityMaterial]

    private var visibleMaterials: [OSOWalkActivityMaterial] {
        Array(materials.suffix(4))
    }

    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(visibleMaterials.enumerated()), id: \.offset) { _, material in
                ZStack {
                    Circle()
                        .fill(Color(red: 55 / 255, green: 30 / 255, blue: 13 / 255))

                    Image(material.dynamicIslandMaterialAssetName)
                        .resizable()
                        .scaledToFit()
                        .padding(7)
                }
                .frame(width: 38, height: 38)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("발견한 재료 \(visibleMaterials.count)개")
    }
}

private struct OSOWalkPawIcon: View {
    let size: CGFloat

    var body: some View {
        Image("dynamic island_footprint_gradient")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel("산책 중")
    }
}

private struct OSOWalkLiveActivityLockScreenView: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [OSOColors.Gradient.start, OSOColors.Gradient.end],
                startPoint: .leading,
                endPoint: .trailing
            )

            if context.state.isItemDiscoveryPresented {
                OSOWalkItemDiscoveryContent(context: context)
                    .padding(.horizontal, 16)
            } else {
                HStack(spacing: 24) {
                    OSOWalkAssetSlot()

                    OSOWalkLiveActivityContent(context: context)

                    Spacer(minLength: 0)
                }
                .padding(.leading, 32)
                .padding(.trailing, 16)
            }
        }
        .frame(maxWidth: .infinity)
        // 라이브 액티비티 사이즈 조절
        .frame(height: 110)
    }
}

private struct OSOWalkItemDiscoveryContent: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            OSOWalkElapsedTime(context: context)

            Text("양파카가\n\(context.state.itemDiscoveryMessage)")
                .font(.system(size: 15, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(OSOColors.Text.onColor)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OSOWalkAssetSlot: View {
    var body: some View {
        Color.clear
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
    }
}

private struct OSOWalkLiveActivityContent: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            OSOWalkElapsedTime(context: context)

            Text("양파카와 \(context.state.formattedDistance)")
                .font(.system(size: 20, weight: .bold))
        }
        .foregroundStyle(OSOColors.Text.onColor)
    }
}

private struct OSOWalkElapsedTime: View {
    let context: ActivityViewContext<OSOWalkActivityAttributes>

    var body: some View {
        HStack(spacing: 3) {
            Text("산책 중")

            Text(
                timerInterval: context.attributes.startedAt...Date.distantFuture,
                countsDown: false,
                showsHours: false
            )
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(OSOColors.Text.onColor.opacity(0.70))
    }
}

#if DEBUG
#Preview(
    "재료 발견 · Expanded",
    as: .dynamicIsland(.expanded),
    using: OSOWalkActivityAttributes(
        startedAt: Date().addingTimeInterval(-648)
    )
) {
    OSOWalkLiveActivity()
} contentStates: {
    OSOWalkActivityAttributes.ContentState(
        distanceCentimeters: 30,
        isItemDiscoveryPresented: true,
        latestDiscoveredItemName: "나뭇가지",
        latestDiscoveredMaterial: .branch,
        discoveredMaterials: [.sand, .water, .stone, .branch]
    )
}

private struct OSOWalkDiscoveryElapsedTimePreviewWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OSOWalkActivityAttributes.self) { _ in
            EmptyView()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    OSOWalkDiscoveryElapsedTime(context: context)
                }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                EmptyView()
            } minimal: {
                EmptyView()
            }
        }
    }
}
#endif
