import SwiftUI

struct OSOHomeView: View {
    @StateObject private var viewModel = OSOHomeViewModel()
    @State private var isGuideBookPresented = false
    @State private var isSettingsPresented = false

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

            if isGuideBookPresented {
                OSOHomeGuideBookOverlay {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isGuideBookPresented = false
                    }
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .background(OSOColors.Orange.deep.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $isSettingsPresented) {
            OSOSettingsView()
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
                doorInteractionArea: viewModel.doorInteractionArea,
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
        VStack {
            HStack {
                Spacer()
                OSOHomeTopMenuView(
                    onBookTapped: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isGuideBookPresented = true
                        }
                    },
                    onSettingsTapped: {
                        isSettingsPresented = true
                    }
                )
            }
            Spacer()
        }
        .safeAreaPadding(.top, OSOHomeDesignTokens.topMenuTopPadding)
        .padding(.trailing, OSOHomeDesignTokens.hudEdgePadding)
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
