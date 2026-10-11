import SwiftUI

struct OSOHomeView: View {
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var emotionPresentationController: OSOEmotionPresentationController
    @StateObject private var viewModel = OSOHomeViewModel()
    @State private var isGuideBookPresented = false
    @State private var isSettingsPresented = false
    @State private var homeScrollOffsetX: CGFloat = 0
    @State private var isEyeControlPresented = false
#if DEBUG
    @State private var isEyeValidationPresented = false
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

            productionEyeButton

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
        .fullScreenCover(isPresented: $isEyeControlPresented) {
            OSOEmotionControlView()
        }
#if DEBUG
        .fullScreenCover(isPresented: $isEyeValidationPresented) {
            OSOEmotionValidationView()
        }
#endif
    }

    private var productionEyeButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button {
                    isEyeControlPresented = true
                } label: {
                    Label("AI Pet 눈", systemImage: "eye.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("AI Pet 눈 열기")
            }
        }
        .padding(.trailing, 18)
        .safeAreaPadding(.bottom, 18)
        .zIndex(20)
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
                Button(action: deviceConnectionManager.toggleConnection) {
                    HStack(spacing: 8) {
                        Image(
                            systemName: deviceConnectionManager.state.isReady
                                ? "antenna.radiowaves.left.and.right.circle.fill"
                                : "antenna.radiowaves.left.and.right"
                        )
                        Text(deviceConnectionManager.state.buttonTitle)
                            .lineLimit(1)
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(
                        deviceConnectionManager.state.isReady
                            ? Color.green.opacity(0.92)
                            : Color.black.opacity(0.72),
                        in: Capsule()
                    )
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(deviceConnectionManager.state.buttonTitle)

                Menu {
                    ForEach(OSOEmotion.allCases, id: \.rawValue) { emotion in
                        Button(emotionTitle(emotion)) {
                            emotionPresentationController.presentEmotion(emotion)
                        }
                    }
                } label: {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.72), in: Circle())
                        .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                }
                .accessibilityLabel("Emotion 실행")

                Button {
                    isEyeValidationPresented = true
                } label: {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.72), in: Circle())
                        .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("눈 감정 검증 열기")

                Spacer()
            }
        }
        .padding(.leading, 18)
        .safeAreaPadding(.bottom, 18)
        .zIndex(20)
    }

    private func emotionTitle(_ emotion: OSOEmotion) -> String {
        switch emotion {
        case .idle: "Idle"
        case .greeting: "Greeting"
        case .happy: "Happy"
        case .surprised: "Surprised"
        case .questioned: "Questioned"
        case .disappointed: "Disappointed"
        case .angry: "Angry"
        }
    }
#endif
}

#Preview {
    OSOHomeView()
        .environmentObject(OSODeviceConnectionManager())
        .environmentObject(OSOEmotionPresentationController())
}
