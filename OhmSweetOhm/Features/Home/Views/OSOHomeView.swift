import SwiftUI

struct OSOHomeView: View {
    @StateObject private var viewModel = OSOHomeViewModel()
    @State private var isGuideBookPresented = false
    @State private var isSettingsPresented = false
    @State private var homeScrollOffsetX: CGFloat = 0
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
            .background(HorizontalScrollBounceDisabler())
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentOffset.x + geometry.contentInsets.leading)
        } action: { _, newOffset in
            homeScrollOffsetX = newOffset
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
