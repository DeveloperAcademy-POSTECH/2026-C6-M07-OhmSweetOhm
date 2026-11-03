import SwiftUI

struct HomeView: View {
    @Binding private var requestsRefrigerator: Bool
    @Binding private var requestsSnackHistory: Bool
    @Binding private var requestsFeedingTutorialAfterHistory: Bool
    private let onShowEyes: () -> Void
    private let onReset: () -> Bool
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @State private var showsHelp = false
    @State private var showsSettings = false
    @State private var requestsDebugLandscape = false
    @State private var showsRefrigerator = false
    @State private var showsSnackHistory = false
    @State private var waitsForTutorialHistoryReturn = false
    @State private var showsFeedingGuide = false

    init(
        requestsRefrigerator: Binding<Bool> = .constant(false),
        requestsSnackHistory: Binding<Bool> = .constant(false),
        requestsFeedingTutorialAfterHistory: Binding<Bool> = .constant(false),
        onShowEyes: @escaping () -> Void = {},
        onReset: @escaping () -> Bool = { false }
    ) {
        _requestsRefrigerator = requestsRefrigerator
        _requestsSnackHistory = requestsSnackHistory
        _requestsFeedingTutorialAfterHistory = requestsFeedingTutorialAfterHistory
        self.onShowEyes = onShowEyes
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
                               pausesCharacter: showsFeedingGuide)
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

                    Button(action: onShowEyes) {
                        Label("눈 화면 보기", systemImage: "eyes")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Colors.Text.onColor)
                            .frame(maxWidth: 260, minHeight: 56)
                            .background(Colors.Orange.main, in: Capsule())
                            .shadow(color: .black.opacity(0.16), radius: 10, y: 5)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .accessibilityIdentifier("show-eye-screen")
                }
                .allowsHitTesting(!showsFeedingGuide)
                .accessibilityHidden(showsFeedingGuide)

                if showsFeedingGuide {
                    HomeFeedingGuideView {
                        showsFeedingGuide = false
                        hasCompletedUT = true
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
            RefrigeratorView(onShowEyes: onShowEyes)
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
        }
        .onChange(of: requestsSnackHistory) { _, _ in openRequestedHistory() }
        .onChange(of: requestsRefrigerator) { _, _ in openRequestedRefrigerator() }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showsHelp) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Label("한 손가락으로 드래그하면 정원을 좌우로 이동할 수 있어요.", systemImage: "arrow.left.and.right")
                    Label("두 손가락을 벌리거나 오므리면 정원을 확대·축소할 수 있어요.", systemImage: "plus.magnifyingglass")
                    Label("정원의 칠판을 누르면 먹은 간식과 이야기를 볼 수 있어요.", systemImage: "list.bullet.rectangle")
                    Label("아이폰을 양파카에 부착하거나 눈 화면 보기 버튼을 누르면 교감할 수 있어요.", systemImage: "eyes")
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
                onShowEyes()
            }
        }) {
            HomeSettingsView(onDebugAttachedMode: { requestsDebugLandscape = true }, onReset: onReset)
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
}

#Preview {
    HomeView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(SeedStore())
        .environmentObject(CharacterAssetStore())
        .environmentObject(HomeGardenStore())
}
