import SwiftUI

struct HomeView: View {
    @Binding private var requestsRefrigerator: Bool
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var showsHelp = false
    @State private var showsSettings = false
    @State private var requestsDebugLandscape = false
    @State private var showsRefrigerator = false

    private let ink = Color(red: 91 / 255, green: 85 / 255, blue: 81 / 255)

    init(requestsRefrigerator: Binding<Bool> = .constant(false)) {
        _requestsRefrigerator = requestsRefrigerator
    }

    var body: some View {
        NavigationStack {
            homeContent
        }
    }

    private var homeContent: some View {
        GeometryReader { geometry in
            ZStack {
                // Render behind the controls through the full screen. Zoomed
                // geometry must not be cropped at the footer's previous boundary.
                HomeGardenView(onOpenRefrigerator: { showsRefrigerator = true })
                    .ignoresSafeArea(.container)

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Spacer()
                        roundButton("도움말", symbol: "questionmark") { showsHelp = true }
                        roundButton("설정", symbol: "gearshape.fill") { showsSettings = true }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                    Text("\(AppPreferences.normalizedPetName(petName))의 공간을 좌우로 돌려 구경해보세요")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 44)
                        .accessibilityIdentifier("home-pet-name")

                    Spacer(minLength: 0)

                    NavigationLink {
                        RefrigeratorView()
                    } label: {
                        Label("냉장고", systemImage: "refrigerator")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Colors.Text.secondary)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Colors.hintBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home-open-refrigerator")
                    .padding(.bottom, 20)

                    GuidingMessageView("냉장고를 눌러 간식을 줄 수 있어요")
                        .padding(.horizontal, 24)
                        .padding(.bottom, max(32, geometry.size.height * 0.09))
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
        .navigationDestination(isPresented: $showsRefrigerator) { RefrigeratorView() }
        .onAppear { openRequestedRefrigerator() }
        .onChange(of: requestsRefrigerator) { _, _ in openRequestedRefrigerator() }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showsHelp) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Label("정원을 좌우로 드래그해서 양파카의 집을 구경해보세요.", systemImage: "arrow.left.and.right")
                    Label("두 손가락을 벌리거나 오므리면 정원을 확대·축소할 수 있어요.", systemImage: "plus.magnifyingglass")
                    Label("기기를 가로로 돌리면 양파카와 교감할 수 있어요.", systemImage: "rotate.right")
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
                InterfaceOrientationCoordinator.shared.enableRotation(preferredOrientation: .landscapeRight)
            }
        }) {
            HomeSettingsView(onDebugAttachedMode: { requestsDebugLandscape = true })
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
