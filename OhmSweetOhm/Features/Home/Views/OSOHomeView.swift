import SwiftUI
import UIKit

struct OSOHomeView: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @AppStorage(OSOAppPreferences.hasDiscoveredHomeHorizontalScrollKey)
    private var hasDiscoveredHorizontalScroll = false

    @StateObject private var viewModel = OSOHomeViewModel()
    @State private var isGuideBookPresented = false
    @State private var isSettingsPresented = false
    @State private var homeScrollOffsetX: CGFloat = 0
    @State private var homeScrollView: UIScrollView?
    @State private var isScrollHintVisible = false
    @State private var scrollHintIconOffset: CGFloat = 0
#if DEBUG
    @StateObject private var esp32Connector = OSOESP32DebugConnector()
#endif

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
                    viewportSize: viewportSize
                )
            }
            .ignoresSafeArea(.container, edges: .all)

            homeHUD

            if isScrollHintVisible {
                homeScrollHint
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(5)
            }

#if DEBUG
            esp32DebugButton
#endif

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
        .navigationDestination(isPresented: $viewModel.isGalleryPresented) {
            GalleryView()
        }
        .fullScreenCover(isPresented: $viewModel.isARModePresented) {
            OSOARContainerView()
        }
        .task {
            await presentScrollHintIfNeeded()
        }
    }
    

    private func scrollingWorld(
        worldSize: CGSize,
        viewportSize: CGSize
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            OSOHomeWorldView(
                worldSize: worldSize,
                viewportSize: viewportSize,
                viewportOffsetX: homeScrollOffsetX,
                sheepArea: viewModel.sheepArea,
                doorInteractionArea: viewModel.doorInteractionArea,
                galleryDoorInteractionArea: viewModel.galleryDoorInteractionArea,
                onEnterARMode: viewModel.enterARMode,
                onEnterGallery: viewModel.enterGallery
            )
            .background(
                HorizontalScrollBounceDisabler { scrollView in
                    if homeScrollView !== scrollView {
                        homeScrollView = scrollView
                    }
                }
            )
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 3)
                .onChanged { _ in
                    discoverHorizontalScroll()
                }
        )
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentOffset.x + geometry.contentInsets.leading)
        } action: { _, newOffset in
            homeScrollOffsetX = newOffset
        }
    }

    private var homeScrollHint: some View {
        VStack {
            Spacer()

            HStack(spacing: 10) {
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 15, weight: .bold))
                    .offset(x: scrollHintIconOffset)

                Text("옆으로 밀어 공간을 둘러보세요")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, OSOHomeDesignTokens.scrollHintHorizontalPadding)
            .frame(height: OSOHomeDesignTokens.scrollHintHeight)
            .background(.black.opacity(0.66), in: Capsule())
            .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("좌우로 쓸어 공간을 둘러볼 수 있습니다")
            .safeAreaPadding(.bottom, scrollHintBottomPadding)
        }
        .allowsHitTesting(false)
    }

    @MainActor
    private func presentScrollHintIfNeeded() async {
        guard !hasDiscoveredHorizontalScroll else { return }

        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled, !hasDiscoveredHorizontalScroll else { return }

        withAnimation(.easeOut(duration: 0.25)) {
            isScrollHintVisible = true
        }

        if !accessibilityReduceMotion {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                scrollHintIconOffset = OSOHomeDesignTokens.scrollHintIconTravel
            }

            guard let homeScrollView else { return }

            homeScrollView.setContentOffset(
                CGPoint(
                    x: OSOHomeDesignTokens.scrollHintNudgeDistance,
                    y: homeScrollView.contentOffset.y
                ),
                animated: true
            )

            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, !hasDiscoveredHorizontalScroll else {
                return
            }

            homeScrollView.setContentOffset(
                CGPoint(x: 0, y: homeScrollView.contentOffset.y),
                animated: true
            )
            try? await Task.sleep(for: .milliseconds(500))
        }

        try? await Task.sleep(for: .seconds(3))
        guard !Task.isCancelled, !hasDiscoveredHorizontalScroll else { return }

        withAnimation(.easeIn(duration: 0.25)) {
            isScrollHintVisible = false
        }
    }

    private func discoverHorizontalScroll() {
        guard !hasDiscoveredHorizontalScroll else { return }

        hasDiscoveredHorizontalScroll = true
        withAnimation(.easeIn(duration: 0.2)) {
            isScrollHintVisible = false
        }
    }

    private var scrollHintBottomPadding: CGFloat {
#if DEBUG
        84
#else
        OSOHomeDesignTokens.scrollHintBottomPadding
#endif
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

#if DEBUG
    private var esp32DebugButton: some View {
        VStack {
            Spacer()

            HStack {
                Button(action: esp32Connector.toggleConnection) {
                    HStack(spacing: 8) {
                        Image(
                            systemName: esp32Connector.state.isConnected
                                ? "antenna.radiowaves.left.and.right.circle.fill"
                                : "antenna.radiowaves.left.and.right"
                        )
                        Text(esp32Connector.state.buttonTitle)
                            .lineLimit(1)
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(
                        esp32Connector.state.isConnected
                            ? Color.green.opacity(0.92)
                            : Color.black.opacity(0.72),
                        in: Capsule()
                    )
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(esp32Connector.state.buttonTitle)

                Spacer()
            }
        }
        .padding(.leading, 18)
        .safeAreaPadding(.bottom, 18)
        .zIndex(20)
    }
#endif
}

#Preview {
    OSOHomeView()
}
