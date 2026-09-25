import SwiftUI

struct OSOHomeView: View {
    @StateObject private var viewModel = OSOHomeViewModel()

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                let viewportSize = geometry.size
                let homeWorldHeight = max(viewportSize.height, 1)
                let homeWorldContentWidth = viewModel.homeWorldContentWidth(
                    for: homeWorldHeight,
                    minimumWidth: viewportSize.width
                )
                let worldSize = CGSize(
                    width: homeWorldContentWidth,
                    height: homeWorldHeight
                )

                scrollingWorld(
                    worldSize: worldSize,
                    viewportWidth: viewportSize.width
                )
                .onAppear {
                    viewModel.updateVisibleWorldRange(
                        scrollOffset: 0,
                        viewportWidth: viewportSize.width,
                        homeWorldContentWidth: homeWorldContentWidth
                    )
                }
                .onChange(of: viewportSize) { _, newViewportSize in
                    viewModel.updateVisibleWorldRange(
                        scrollOffset: viewModel.visibleWorldRange.lowerBound * homeWorldContentWidth,
                        viewportWidth: newViewportSize.width,
                        homeWorldContentWidth: viewModel.homeWorldContentWidth(
                            for: max(newViewportSize.height, 1),
                            minimumWidth: newViewportSize.width
                        )
                    )
                }
            }
            .ignoresSafeArea(.container, edges: .all)

            homeHUD
        }
        .background(Color(red: 0.77, green: 0.28, blue: 0.06).ignoresSafeArea())
        .onAppear {
            viewModel.startAutonomousHomeLife()
        }
        .onDisappear {
            viewModel.stopAutonomousHomeLife()
        }
        .fullScreenCover(isPresented: $viewModel.isARModePresented) {
            OSOARContainerView()
        }
    }

    private func scrollingWorld(
        worldSize: CGSize,
        viewportWidth: CGFloat
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            OSOHomeWorldView(
                worldSize: worldSize,
                landmarks: viewModel.landmarks,
                yampacaWorldPosition: viewModel.yampacaWorldPosition,
                currentActivity: viewModel.currentActivity,
                yampacaMovementDuration: viewModel.yampacaMovementDuration,
                doorInteractionArea: viewModel.doorInteractionArea,
                onYampacaPositionChanged: viewModel.updateYampacaPosition,
                onEnterARMode: viewModel.enterARMode
            )
            .background {
                GeometryReader { worldGeometry in
                    Color.clear.preference(
                        key: OSOHomeScrollOffsetPreferenceKey.self,
                        value: max(
                            0,
                            -worldGeometry.frame(
                                in: .named(OSOHomeCoordinateSpace.scrollViewport)
                            ).minX
                        )
                    )
                }
            }
        }
        .coordinateSpace(name: OSOHomeCoordinateSpace.scrollViewport)
        .onPreferenceChange(OSOHomeScrollOffsetPreferenceKey.self) { scrollOffset in
            viewModel.updateVisibleWorldRange(
                scrollOffset: scrollOffset,
                viewportWidth: viewportWidth,
                homeWorldContentWidth: worldSize.width
            )
        }
    }

    @ViewBuilder
    private var homeHUD: some View {
        if let nearbyLandmark = viewModel.nearbyLandmark {
            VStack {
                OSOHomeLandmarkInfoView(landmark: nearbyLandmark)
                    .padding(.top, 12)
                Spacer()
            }
            .padding(.horizontal, OSOHomeDesignTokens.hudEdgePadding)
            .allowsHitTesting(false)
        }

        if viewModel.isDirectionGuideEnabled {
            OSOHomeDirectionGuideView(
                leftLandmark: viewModel.nearestLeftLandmark,
                rightLandmark: viewModel.nearestRightLandmark
            )
        }

        VStack {
            Spacer()
            HStack {
                Spacer()
                Button(action: viewModel.toggleDirectionGuide) {
                    OSODirectionSignIcon()
                        .padding(11)
                        .background(
                            viewModel.isDirectionGuideEnabled
                                ? AnyShapeStyle(Color.orange.opacity(0.9))
                                : AnyShapeStyle(.regularMaterial),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .frame(width: 58, height: 58)
                .contentShape(Circle())
                .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                .accessibilityLabel(
                    viewModel.isDirectionGuideEnabled
                        ? "방향 안내 끄기"
                        : "방향 안내 켜기"
                )
            }
        }
        .padding(OSOHomeDesignTokens.hudEdgePadding)
    }
}

private struct OSOHomeScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

#Preview {
    OSOHomeView()
}
