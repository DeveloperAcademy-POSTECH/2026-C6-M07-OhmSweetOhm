import SwiftUI
import UIKit

struct OSOHomeView: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var emotionPresentationController: OSOEmotionPresentationController

    @StateObject private var viewModel = OSOHomeViewModel()

    @AppStorage(OSOAppPreferences.homeGuidebookSeenKey) private var hasSeenGuidebook = false
    @State private var isGuideBookPresented = false
    @State private var isSettingsPresented = false
    @State private var homeScrollOffsetX: CGFloat = 0

    // MARK: - Home Scroll Hint
    @State private var homeScrollView: UIScrollView?
    @State private var isScrollHintVisible = false
    @State private var scrollHintIconOffset: CGFloat = 0
    @State private var hasDiscoveredHorizontalScrollThisVisit = false

    // MARK: - Eye Control
    @State private var isEyeControlPresented = false

#if DEBUG
    @State private var isEyeValidationPresented = false
#endif

    // MARK: - Body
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

            // 홈 가로 스크롤 안내
            if isScrollHintVisible {
                homeScrollHint
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(5)
            }

            // 눈 제어 화면 진입 버튼
            productionEyeButton

#if DEBUG
            esp32DebugButton
#endif

            if isGuideBookPresented {
                OSOHomeGuideBookOverlay {
                    hasSeenGuidebook = true
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isGuideBookPresented = false
                    }
                }
                .transition(.opacity)
                .zIndex(30)
            }
        }
        .background(OSOColors.Orange.deep.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !isEyeControlPresented else { return }
            OSOInterfaceOrientationCoordinator.shared.enableHomeRotation()
            if !hasSeenGuidebook { isGuideBookPresented = true }
        }
        .onDisappear {
            guard !isEyeControlPresented else { return }
            OSOInterfaceOrientationCoordinator.shared.restoreAppPortrait()
        }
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
        .task {
            hasDiscoveredHorizontalScrollThisVisit = false
            isScrollHintVisible = false
            scrollHintIconOffset = 0

        }
        .task(id: isGuideBookPresented) {
            guard !isGuideBookPresented else { return }
            await presentScrollHintIfNeeded()
        }
    }

    // MARK: - Eye Control Button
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
                        .background(
                            Color.black.opacity(0.72),
                            in: Capsule()
                        )
                        .shadow(
                            color: .black.opacity(0.22),
                            radius: 6,
                            y: 3
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("AI Pet 눈 열기")
            }
        }
        .padding(.trailing, 18)
        .safeAreaPadding(.bottom, 18)
        .zIndex(20)
    }

    // MARK: - Scrolling World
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
            max(
                0,
                geometry.contentOffset.x
                    + geometry.contentInsets.leading
            )
        } action: { _, newOffset in
            homeScrollOffsetX = newOffset
        }
    }

    // MARK: - Home Scroll Hint
    private var homeScrollHint: some View {
        VStack {
            Spacer()

            OSOHintBookView(
                systemImage: "arrow.left.and.right",
                message: "옆으로 밀어 공간을 둘러보세요",
                symbolOffsetX: scrollHintIconOffset
            )
            .shadow(
                color: .black.opacity(0.22),
                radius: 8,
                y: 4
            )
            .accessibilityLabel(
                "좌우로 쓸어 공간을 둘러볼 수 있습니다"
            )
            .safeAreaPadding(
                .bottom,
                scrollHintBottomPadding
            )
        }
        .allowsHitTesting(false)
    }

    // MARK: - Scroll Hint Presentation
    @MainActor
    private func presentScrollHintIfNeeded() async {
        guard !hasDiscoveredHorizontalScrollThisVisit else {
            return
        }

        try? await Task.sleep(for: .milliseconds(700))

        guard !Task.isCancelled,
              !hasDiscoveredHorizontalScrollThisVisit else {
            return
        }

        withAnimation(.easeOut(duration: 0.25)) {
            isScrollHintVisible = true
        }

        if !accessibilityReduceMotion {
            withAnimation(
                .easeInOut(duration: 0.7)
                    .repeatForever(autoreverses: true)
            ) {
                scrollHintIconOffset =
                    OSOHomeDesignTokens.scrollHintIconTravel
            }

            if let homeScrollView {
                homeScrollView.setContentOffset(
                    CGPoint(
                        x: OSOHomeDesignTokens.scrollHintNudgeDistance,
                        y: homeScrollView.contentOffset.y
                    ),
                    animated: true
                )

                try? await Task.sleep(for: .milliseconds(600))

                guard !Task.isCancelled,
                      !hasDiscoveredHorizontalScrollThisVisit else {
                    return
                }

                homeScrollView.setContentOffset(
                    CGPoint(
                        x: 0,
                        y: homeScrollView.contentOffset.y
                    ),
                    animated: true
                )

                try? await Task.sleep(for: .milliseconds(500))
            }
        }

        try? await Task.sleep(for: .seconds(3))

        guard !Task.isCancelled,
              !hasDiscoveredHorizontalScrollThisVisit else {
            return
        }

        withAnimation(.easeIn(duration: 0.25)) {
            isScrollHintVisible = false
        }
    }

    // MARK: - Scroll Discovery
    private func discoverHorizontalScroll() {
        guard !hasDiscoveredHorizontalScrollThisVisit else {
            return
        }

        hasDiscoveredHorizontalScrollThisVisit = true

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

    // MARK: - Home HUD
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
        .safeAreaPadding(
            .top,
            OSOHomeDesignTokens.topMenuTopPadding
        )
        .padding(
            .trailing,
            OSOHomeDesignTokens.hudEdgePadding
        )
    }

    // MARK: - ESP32 Debug Controls
#if DEBUG
    private var esp32DebugButton: some View {
        VStack {
            Spacer()

            HStack {
                Button(
                    action: deviceConnectionManager.toggleConnection
                ) {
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
                    .shadow(
                        color: .black.opacity(0.22),
                        radius: 6,
                        y: 3
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    deviceConnectionManager.state.buttonTitle
                )

                // 감정 테스트 메뉴
                Menu {
                    ForEach(
                        OSOEmotion.allCases,
                        id: \.rawValue
                    ) { emotion in
                        Button(emotionTitle(emotion)) {
                            emotionPresentationController
                                .presentEmotion(emotion)
                        }
                    }
                } label: {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            Color.black.opacity(0.72),
                            in: Circle()
                        )
                        .shadow(
                            color: .black.opacity(0.22),
                            radius: 6,
                            y: 3
                        )
                }
                .accessibilityLabel("Emotion 실행")

                // 눈 감정 검증 화면
                Button {
                    isEyeValidationPresented = true
                } label: {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            Color.black.opacity(0.72),
                            in: Circle()
                        )
                        .shadow(
                            color: .black.opacity(0.22),
                            radius: 6,
                            y: 3
                        )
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

    // MARK: - Emotion Title
    private func emotionTitle(
        _ emotion: OSOEmotion
    ) -> String {
        switch emotion {
        case .idle:
            "Idle"
        case .greeting:
            "Greeting"
        case .happy:
            "Happy"
        case .surprised:
            "Surprised"
        case .questioned:
            "Questioned"
        case .disappointed:
            "Disappointed"
        case .angry:
            "Angry"
        }
    }
#endif
}

// MARK: - Preview
#Preview {
    OSOHomeView()
        .environmentObject(
            OSODeviceConnectionManager()
        )
        .environmentObject(
            OSOEmotionPresentationController()
        )
}
