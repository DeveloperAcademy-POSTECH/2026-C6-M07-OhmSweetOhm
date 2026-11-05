import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var seedStore: SeedStore
    @Environment(\.decorativeScenesPaused) private var decorativeScenesPaused
    @Binding private var requestsRefrigerator: Bool
    @Binding private var requestsSnackHistory: Bool
    @Binding private var requestsFeedingTutorialAfterHistory: Bool
    @Binding private var requestsPreparedSnackID: UUID?
    @State private var preparedSnackID: UUID?
    private let onShowEyes: () -> Void
    private let onPreviewEyes: () -> Void
    private let onReset: () -> Bool
    private let initiallyShowsFeedingGuide: Bool
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.selectedUTModeKey) private var selectedUTMode = UTMode.a
    @AppStorage(AppPreferences.hasCompletedBFeedingIntroKey) private var hasCompletedBFeedingIntro = false
    @State private var opensArchiveOnNextVisit = false
    @State private var showsFeedingPreparationError = false
    @State private var showsHelp = false
    @State private var showsSettings = false
    @State private var requestsDebugLandscape = false
    @State private var showsRefrigerator = false
    @State private var showsSnackHistory = false
    @State private var waitsForTutorialHistoryReturn = false
    @State private var showsFeedingGuide = false
    @State private var feedingGuideScene: HomeGardenScene?

    init(
        requestsRefrigerator: Binding<Bool> = .constant(false),
        requestsSnackHistory: Binding<Bool> = .constant(false),
        requestsFeedingTutorialAfterHistory: Binding<Bool> = .constant(false),
        requestsPreparedSnackID: Binding<UUID?> = .constant(nil),
        initiallyShowsFeedingGuide: Bool = false,
        onShowEyes: @escaping () -> Void = {},
        onPreviewEyes: @escaping () -> Void = {},
        onReset: @escaping () -> Bool = { false }
    ) {
        _requestsRefrigerator = requestsRefrigerator
        _requestsSnackHistory = requestsSnackHistory
        _requestsFeedingTutorialAfterHistory = requestsFeedingTutorialAfterHistory
        _requestsPreparedSnackID = requestsPreparedSnackID
        self.initiallyShowsFeedingGuide = initiallyShowsFeedingGuide
        _showsFeedingGuide = State(initialValue: initiallyShowsFeedingGuide)
        self.onShowEyes = onShowEyes
        self.onPreviewEyes = onPreviewEyes
        self.onReset = onReset
    }

    var body: some View {
        NavigationStack {
            homeContent
        }
    }

    private var homeContent: some View {
        GeometryReader { _ in
            ZStack {
                // Render behind the controls through the full screen. Zoomed
                // geometry must not be cropped at the footer's previous boundary.
                HomeGardenView(onOpenRefrigerator: { showsRefrigerator = true },
                               onOpenHistory: { showsSnackHistory = true },
                               onOpenSnackList: {
                                   preparedSnackID = nil
                                   opensArchiveOnNextVisit = true
                                   showsRefrigerator = true
                               },
                               onEnterAttachedMode: onShowEyes,
                               pausesCharacter: showsFeedingGuide || showsSettings || showsHelp || decorativeScenesPaused,
                               onPresentationReady: { feedingGuideScene = $0 })
                    .ignoresSafeArea(.container)
                    .allowsHitTesting(!showsFeedingGuide)
                    .accessibilityHidden(showsFeedingGuide)

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Spacer()
                        roundButton("도움말", symbol: "questionmark") { showsHelp = true }
                        roundButton("설정", symbol: "gearshape.fill") { showsSettings = true }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                    Spacer(minLength: 0)
                }
                .allowsHitTesting(!showsFeedingGuide)
                .accessibilityHidden(showsFeedingGuide)

                if showsFeedingGuide {
                    HomeFeedingGuideView(sourceScene: feedingGuideScene) {
                        guard showsFeedingGuide else { return }
                        if selectedUTMode == .a && seedStore.prepareAHandOnboardingSnack() == nil {
                            showsFeedingPreparationError = true
                            return
                        }
                        opensArchiveOnNextVisit = true
                        preparedSnackID = nil
                        showsFeedingGuide = false
                        if selectedUTMode == .b {
                            hasCompletedBFeedingIntro = true
                        } else {
                            hasCompletedUT = true
                        }
                        showsRefrigerator = true
                    }
                    .ignoresSafeArea(.container)
                }
            }
        }
        .background {
            GeometryReader { geometry in
                Image("Background")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
        }
        .navigationTitle("홈")
        .navigationDestination(isPresented: $showsRefrigerator) {
            RefrigeratorView(initiallyShowsSnackArchive: opensArchiveOnNextVisit && preparedSnackID == nil,
                             initiallySelectedSeedID: preparedSnackID, onShowEyes: onShowEyes)
        }
        .navigationDestination(isPresented: $showsSnackHistory) { SnackHistoryView() }
        .onChange(of: showsSnackHistory) { wasShowing, isShowing in
            if wasShowing && !isShowing && waitsForTutorialHistoryReturn {
                waitsForTutorialHistoryReturn = false
                showsFeedingGuide = true
            }
        }
        .onAppear {
            openRequestedRefrigerator()
            openRequestedHistory()
            openRequestedPreparedSnack()
        }
        .onChange(of: requestsSnackHistory) { _, _ in openRequestedHistory() }
        .onChange(of: requestsRefrigerator) { _, _ in openRequestedRefrigerator() }
        .onChange(of: requestsPreparedSnackID) { _, _ in openRequestedPreparedSnack() }
        .onChange(of: showsRefrigerator) { _, isShowing in
            if !isShowing {
                preparedSnackID = nil
                opensArchiveOnNextVisit = false
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showsHelp) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Label("한 손가락으로 드래그하면 정원을 좌우로 이동할 수 있어요.", systemImage: "arrow.left.and.right")
                    Label("두 손가락을 벌리거나 오므리면 정원을 확대·축소할 수 있어요.", systemImage: "plus.magnifyingglass")
                    Label("정원의 칠판을 누르면 먹은 간식과 이야기를 볼 수 있어요.", systemImage: "list.bullet.rectangle")
                    Label("섬 오른쪽의 대나무 숲을 누르면 양파카가 걸어가요. 부착 안내가 나오면 아이폰을 가로로 돌려 교감해보세요.", systemImage: "leaf")
                    Label("설정에서 이름과 기기 연결을 변경할 수 있어요.", systemImage: "gearshape")
                    Spacer()
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .navigationTitle("도움말")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("완료") { showsHelp = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsSettings, onDismiss: {
            if requestsDebugLandscape {
                requestsDebugLandscape = false
                onPreviewEyes()
            }
        }) {
            HomeSettingsView(onDebugAttachedMode: { requestsDebugLandscape = true }, onReset: onReset)
        }
        .alert("온보딩 간식을 준비하지 못했어요", isPresented: $showsFeedingPreparationError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(seedStore.storageError ?? "저장 공간을 확인하고 다시 시도해 주세요.")
        }
        .accessibilityIdentifier("home-screen")
    }

    private func roundButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.gray)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.85), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func openRequestedHistory() {
        guard requestsSnackHistory else { return }
        requestsSnackHistory = false
        if requestsFeedingTutorialAfterHistory {
            requestsFeedingTutorialAfterHistory = false
            waitsForTutorialHistoryReturn = true
        }
        showsSnackHistory = true
    }

    private func openRequestedRefrigerator() {
        guard requestsRefrigerator else { return }
        requestsRefrigerator = false
        showsRefrigerator = true
    }

    private func openRequestedPreparedSnack() {
        guard let id = requestsPreparedSnackID else { return }
        preparedSnackID = id
        requestsPreparedSnackID = nil
        showsRefrigerator = true
    }
}

#Preview {
    HomeView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(SeedStore())
        .environmentObject(CharacterAssetStore())
        .environmentObject(HomeGardenStore())
}
