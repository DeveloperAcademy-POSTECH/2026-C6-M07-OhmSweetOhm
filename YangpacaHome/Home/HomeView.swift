import SwiftUI

struct HomeView: View {
    /// Optional event emitted when the built-in settings screen opens.
    var onSettingsRequested: () -> Void
    var connectedDeviceName: String?
    var onConnectDeviceRequested: (() -> Void)?
    @StateObject private var store: MemoryStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var collection = false
    @State private var wishlist = false
    @State private var settings = false
    @State private var showsCompletedMemory = false
    @State private var selectedMemory: Memory?
    @State private var showOnboarding = false
    @MainActor init(store: MemoryStore? = nil, onSettingsRequested: @escaping () -> Void = {}, connectedDeviceName: String? = nil, onConnectDeviceRequested: (() -> Void)? = nil) {
        self.connectedDeviceName = connectedDeviceName
        self.onConnectDeviceRequested = onConnectDeviceRequested
        _store = StateObject(wrappedValue: store ?? MemoryStore())
        self.onSettingsRequested = onSettingsRequested
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                HomeWorldView(memories: store.memories, addedAt: store.latestAddedAt,
                              detachedAt: store.lastDetachedAt, isPlaying: homeIsVisible,
                              onOpenCollection: openCollection, onSelectMemory: { selectedMemory = $0 })
                VStack {
                    Image("YangpacaneFlatLogo").resizable().scaledToFit()
                        .colorMultiply(Palette.logoIvory)
                        .frame(width: min(landscape ? 154 : 182, max(80, geo.size.width - 220)), height: landscape ? 40 : 54)
                        .allowsHitTesting(false).accessibilityLabel("양파카네")
                    Spacer()
                }
                .padding(.top, landscape ? 12 : max(geo.safeAreaInsets.top, 60) + 8)
                HomeMenuView(compact: landscape,
                             topInset: landscape ? 8 : max(geo.safeAreaInsets.top, 60),
                             bottomInset: max(geo.safeAreaInsets.bottom, 20) + 22,
                             memoryCount: store.memories.count,
                             onWishlist: openWishlist,
                             onSettings: openSettings, onCollection: openCollection)
                Group {
                    if showsCompletedMemory {
                        LatestMemoryBubbleView(content: .memory(store.recent),
                            width: min(geo.size.width * (landscape ? 0.26 : 0.66), 310),
                            onSelectMemory: { memory in selectedMemory = memory }, onSelectMission: openWishlist)
                    } else {
                        WishSpeechBubbleView(wish: currentWish, onOpen: openWishlist)
                            .frame(width: min(geo.size.width * (landscape ? 0.31 : 0.78), 360))
                    }
                }
                .position(x: geo.size.width * (landscape ? 0.80 : (showsCompletedMemory ? 0.60 : 0.58)) - (showsCompletedMemory ? 0 : 8),
                          y: landscape ? geo.size.height * 0.31 : (showsCompletedMemory ? geo.size.height * 0.36 + Self.worldShift - 32 : geo.size.height * 0.436))
                #if DEBUG
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) { showsCompletedMemory.toggle() }
                } label: {
                    Label(showsCompletedMemory ? "위시리스트 보기" : "기억 완성 말풍선 보기", systemImage: "bubble.left.and.bubble.right")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 13).padding(.vertical, 11)
                        .background(.white.opacity(0.88), in: Capsule())
                }
                .buttonStyle(.plain).accessibilityIdentifier("bubblePreviewToggle")
                .padding(.trailing, 18).padding(.bottom, max(geo.safeAreaInsets.bottom, 20) + 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                #endif
            }.foregroundStyle(Palette.ink)
        }.ignoresSafeArea()
        .fullScreenCover(isPresented: $collection) {
            NavigationStack { CollectionView(store: store, onClose: { collection = false }) }.tint(Palette.orange)
        }
        .appOverlay(isPresented: $wishlist) {
            WishlistView(completedIDs: store.completedWishIDs, onClose: { wishlist = false })
        }
        .fullScreenCover(isPresented: $settings) {
            SettingsView(connectedDeviceName: connectedDeviceName, onConnectDeviceRequested: onConnectDeviceRequested,
                         onClose: { settings = false })
        }
        .fullScreenCover(item: $selectedMemory) { memory in NavigationStack { JournalView(store: store, memoryID: memory.id) }.tint(Palette.orange) }
        .fullScreenCover(isPresented: $showOnboarding) { OnboardingView { store.onboarded = true; showOnboarding = false } }
        .onAppear {
            showOnboarding = !store.onboarded && !ProcessInfo.processInfo.arguments.contains("--skip-onboarding")
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--preview-collection") { collection = true }
            if args.contains("--preview-wishlist") { wishlist = true }
            if args.contains("--preview-settings") { settings = true }
            if args.contains("--preview-memory-bubble") { showsCompletedMemory = true }
            if args.contains("--preview-landscape") {
                Task { @MainActor in
                    // Preview only: wait for the window and any settings sheet to appear.
                    try? await Task.sleep(for: .seconds(1))
                    OrientationController.shared.setLandscape(true)
                }
            }
            if args.contains("--preview-attached") { store.lastDetachedAt = Date() }
            if args.contains("--preview-journal") {
                selectedMemory = args.contains("--journal-ordinary") ? store.memories.first(where: { !$0.isSpecial }) : store.recent
            }
            #endif
        }
        .onChange(of: store.latestAddedAt) { _, addedAt in
            if addedAt != nil { showsCompletedMemory = true }
        }
        .task { await ArtworkCache.prepareWishlist() }
        .alert("저장 안내", isPresented: Binding(get: { store.storageError != nil }, set: { if !$0 { store.storageError = nil } })) {
            Button("확인") { store.storageError = nil }
        } message: { Text(store.storageError ?? "") }
    }
    /// Downward offset (pt) of the background and every world-anchored element.
    private static let worldShift = HomeWorldView.worldShift
    private func openCollection() { collection = true }
    private func openSettings() { settings = true; onSettingsRequested() }
    private func openWishlist() { wishlist = true }
    private var currentWish: WarpWish? {
        WarpWish.all.first { !store.completedWishIDs.contains($0.id) }
    }
    private var homeIsVisible: Bool {
        scenePhase == .active && !collection && !wishlist && !settings && selectedMemory == nil && !showOnboarding
    }

}
