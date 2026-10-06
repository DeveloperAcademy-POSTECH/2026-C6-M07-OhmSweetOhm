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

                scrollingWorld(worldSize: worldSize)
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
        .navigationDestination(isPresented: $viewModel.isGalleryPresented) {
            GalleryView()
        }
        .fullScreenCover(isPresented: $viewModel.isARModePresented) {
            OSOARContainerView()
        }
    }

    private func scrollingWorld(worldSize: CGSize) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            OSOHomeWorldView(
                worldSize: worldSize,
                sheepArea: viewModel.sheepArea,
                doorInteractionArea: viewModel.doorInteractionArea,
                galleryDoorInteractionArea: viewModel.galleryDoorInteractionArea,
                onEnterARMode: viewModel.enterARMode,
                onEnterGallery: viewModel.enterGallery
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

#Preview {
    OSOHomeView()
}
