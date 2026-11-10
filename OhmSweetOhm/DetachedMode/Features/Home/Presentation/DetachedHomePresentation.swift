import SwiftUI

struct DetachedHomePresentation: View {
    /// Optional event emitted when the built-in settings screen opens.
    var onSettingsRequested: () -> Void
    var connectedDeviceName: String?
    var onConnectDeviceRequested: (() -> Void)?
    @ObservedObject private var store: MemoryStore
    var onEnterAttachedMode: () -> Void = {}
    var onOpenHostSettings: () -> Void = {}
    @Binding var collectionRequested: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorativeScenesPaused) private var decorativeScenesPaused
    @State private var collection = false
    @State private var wishlist = false
    @State private var wishlistGuide = false
    @AppStorage("oso.detached.activeWishID.v2") private var selectedWishID = "greeting"
    @State private var settings = false
    @State private var pendingConnection = false
    @State private var pendingHostSettings = false
    @State private var pendingInteraction = false
    @State private var showsCompletedMemory = false
    @State private var selectedMemory: Memory?
    #if DEBUG
    @AppStorage("yangpaca.debug.selectedHomeBackground.v2") private var backgroundRaw = HomeBackgroundStyle.skyWall.rawValue
    #endif
    private var background: HomeBackgroundStyle {
        #if DEBUG
        HomeBackgroundStyle(rawValue: backgroundRaw) ?? .skyWall
        #else
        .skyWall
        #endif
    }
    @MainActor init(store: MemoryStore? = nil, onSettingsRequested: @escaping () -> Void = {}, connectedDeviceName: String? = nil, onConnectDeviceRequested: (() -> Void)? = nil, collectionRequested: Binding<Bool> = .constant(false), onEnterAttachedMode: @escaping () -> Void = {}, onOpenHostSettings: @escaping () -> Void = {}) {
        _collectionRequested = collectionRequested
        self.onEnterAttachedMode = onEnterAttachedMode
        self.onOpenHostSettings = onOpenHostSettings
        self.connectedDeviceName = connectedDeviceName
        self.onConnectDeviceRequested = onConnectDeviceRequested
        self.store = store ?? MemoryStore()
        self.onSettingsRequested = onSettingsRequested
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                HomeWorldView(memories: store.memories, addedAt: store.latestAddedAt,
                              detachedAt: store.lastDetachedAt, isPlaying: homeIsVisible,
                              showsCompletedMemory: showsCompletedMemory,
                              background: background,
                              onOpenCollection: openCollection, onSelectMemory: { selectedMemory = $0 })
                VStack {
                    Image("YangpacaneFlatLogo").resizable().scaledToFit()
                        .frame(width: min(landscape ? 154 : 182, max(80, geo.size.width - 220)), height: landscape ? 40 : 54)
                        .padding(.top, 10)
                        .allowsHitTesting(false).accessibilityLabel("양파카네")
                    Spacer()
                }
                .padding(.top, landscape ? 12 : max(geo.safeAreaInsets.top, 60) + 8)
                HomeMenuView(compact: landscape,
                             topInset: landscape ? 8 : max(geo.safeAreaInsets.top, 60) + 16,
                             bottomInset: max(geo.safeAreaInsets.bottom, 20) + 22,
                             memoryCount: store.memories.count,
                             onWishlist: openWishlist,
                             onSettings: openSettings, onCollection: openCollection)
                Group {
                    if showsCompletedMemory {
                        LatestMemoryBubbleView(content: .memory(store.recent),
                            width: min(geo.size.width * (landscape ? 0.31 : 0.78), 310),
                            onSelectMemory: { memory in selectedMemory = memory }, onSelectMission: openWishlist)
                    } else {
                        WishSpeechBubbleView(wish: currentWish, message: currentWishMessage, onOpen: { wishlistGuide = true })
                            .frame(width: min(geo.size.width * (landscape ? 0.31 : 0.724), 360))
                    }
                }
                .position(x: geo.size.width * (landscape ? 0.80 : (showsCompletedMemory ? 0.53 : 0.51)),
                          y: landscape ? geo.size.height * 0.31 : (showsCompletedMemory ? geo.size.height * 0.49 : geo.size.height * 0.503))
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--show-detached-debug-controls") {
                VStack(alignment: .leading, spacing: 8) {
                    HomePreviewButton(title: "배경 비교 · " + (background == .orange ? "주황" : "밝은 낮"),
                                      symbol: "arrow.left.arrow.right", identifier: "backgroundPreviewToggle") {
                        backgroundRaw = (background == .orange ? HomeBackgroundStyle.skyWall : .orange).rawValue
                    }
                    HomePreviewButton(title: showsCompletedMemory ? "위시리스트 보기" : "기억 완성 말풍선 보기",
                                      symbol: "bubble.left.and.bubble.right", identifier: "bubblePreviewToggle") {
                        withAnimation(.easeInOut(duration: 0.22)) { showsCompletedMemory.toggle() }
                    }
                }
                .padding(.leading, 18).padding(.bottom, max(geo.safeAreaInsets.bottom, 20) + 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                #endif
            }.foregroundStyle(Palette.ink)
        }.ignoresSafeArea()
        .fullScreenCover(isPresented: $collection) {
            NavigationStack { CollectionView(store: store, onClose: { collection = false }) }.tint(Palette.orange)
        }
        .appOverlay(isPresented: $wishlist) {
            WishlistView(completedIDs: store.completedWishIDs, onClose: { wishlist = false }) { wish in
                selectedWishID = wish.id
                showsCompletedMemory = false
                wishlist = false
                wishlistGuide = true
            }
        }
        .appOverlay(isPresented: $wishlistGuide) {
            WishlistGuideView(message: currentWishMessage, onClose: { wishlistGuide = false }) {
                wishlistGuide = false
                onEnterAttachedMode()
            }
        }
        .fullScreenCover(isPresented: $settings, onDismiss: {
            if pendingConnection { pendingConnection = false; onConnectDeviceRequested?() }
            if pendingHostSettings { pendingHostSettings = false; onOpenHostSettings() }
            if pendingInteraction { pendingInteraction = false; onEnterAttachedMode() }
        }) {
            SettingsView(connectedDeviceName: connectedDeviceName, onConnectDeviceRequested: { pendingConnection = true; settings = false },
                         onClose: { settings = false }, onHostSettings: { pendingHostSettings = true; settings = false },
                         onStartInteraction: { pendingInteraction = true; settings = false })
        }
        .memoryDetailPopup(store: store, selection: $selectedMemory)

        .onAppear {
            AppTypography.register()
            showsCompletedMemory = store.recentMemory() != nil
            if collectionRequested { collection = true; collectionRequested = false }
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let value = args.first(where: { $0.hasPrefix("--home-background=") })?.split(separator: "=").last,
               let style = HomeBackgroundStyle(rawValue: String(value)) { backgroundRaw = style.rawValue }
            if args.contains("--preview-collection") { collection = true }
            if args.contains("--preview-wishlist") { wishlist = true }
            if args.contains("--preview-wishlist-guide") { wishlistGuide = true }
            if args.contains("--preview-settings") { settings = true }
            if args.contains("--preview-memory-bubble") { showsCompletedMemory = true }
            if args.contains("--preview-landscape") {
                Task { @MainActor in
                    // Preview only: wait for the window and any settings sheet to appear.
                    try? await Task.sleep(for: .seconds(1))
                    onEnterAttachedMode()
                }
            }
            if args.contains("--preview-attached") { store.lastDetachedAt = Date() }
            if args.contains("--preview-journal") {
                selectedMemory = args.contains("--journal-ordinary") ? store.memories.first(where: { !$0.isSpecial }) : store.recent
            }
            #endif
        }
        .onChange(of: collectionRequested) { _, requested in
            if requested { collection = true; collectionRequested = false }
        }
        .onChange(of: store.latestAddedAt) { _, addedAt in
            if addedAt != nil { showsCompletedMemory = true }
        }
        .task {
            await ArtworkCache.prepareWishlist()
        }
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
        let available = WarpWish.all.filter { !store.completedWishIDs.contains($0.id) }
        return available.first { $0.id == selectedWishID } ?? available.first
    }
    // Both surfaces receive exactly the same selected character line.
    private var currentWishMessage: String {
        currentWish?.thought ?? "다음에 만나면 함께 찾아보고 싶어."
    }
    private var homeIsVisible: Bool {
        scenePhase == .active && !decorativeScenesPaused && !collection && !wishlist && !wishlistGuide && !settings && selectedMemory == nil
    }

}

#if DEBUG
private struct HomePreviewButton: View {
    let title: String
    let symbol: String
    let identifier: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.jua(size: 11, weight: .semibold))
                .padding(.horizontal, 13).padding(.vertical, 11)
                .background(.white.opacity(0.88), in: Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier(identifier)
    }
}
#endif
