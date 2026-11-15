import SwiftUI

struct DetachedHomePresentation: View {
    /// Optional event emitted when the built-in settings screen opens.
    var onSettingsRequested: () -> Void
    var connectedDeviceName: String?
    var onConnectDeviceRequested: (() -> Void)?
    @ObservedObject private var store: MemoryStore
    var onEnterAttachedMode: () -> Void = {}
    var onEnterWishlistMode: (String) -> Void = { _ in }
    var onOpenHostSettings: () -> Void = {}
    var onReset: () -> Bool = { false }
    @Binding var collectionRequested: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorativeScenesPaused) private var decorativeScenesPaused
    @AppStorage(AppPreferences.hasStartedTutorialKey) private var hasStartedTutorial = false
    @AppStorage(AppPreferences.hasCompletedTutorialMemoryGuideKey) private var hasCompletedMemoryGuide = false
    let returnPresentationID: UUID?
    let completedWishID: String?
    @State private var returnJourney = HomeReturnJourney(startingOnEntry: true)
    @State private var handledReturnID: UUID?
    @State private var showsWishCompletion = false
    @State private var collection = false
    @State private var showsEmptyFavorites = false
    @State private var favoriteGalleryID: String?
    @State private var wishlist = false
    @State private var wishlistGuide = false
    @State private var wishlistAttachmentGuide = false
    @State private var pendingWishlistAttachment = false
    @State private var pendingWishlistPerformance = false
    @AppStorage("oso.detached.activeWishID.v2") private var selectedWishID = "greeting"
    @State private var settings = false
    @State private var pendingConnection = false
    @State private var pendingHostSettings = false
    @State private var pendingInteraction = false
    @State private var showsCompletedMemory = false
    @State private var selectedMemory: Memory?
    #if DEBUG
    @State private var backgroundRaw = HomeBackgroundStyle.skyWall.rawValue
    #endif
    private var background: HomeBackgroundStyle {
        #if DEBUG
        HomeBackgroundStyle(rawValue: backgroundRaw) ?? .skyWall
        #else
        .skyWall
        #endif
    }
    @MainActor init(store: MemoryStore? = nil, returnPresentationID: UUID? = nil, onSettingsRequested: @escaping () -> Void = {}, connectedDeviceName: String? = nil, onConnectDeviceRequested: (() -> Void)? = nil, collectionRequested: Binding<Bool> = .constant(false), onEnterAttachedMode: @escaping () -> Void = {}, onEnterWishlistMode: @escaping (String) -> Void = { _ in }, onOpenHostSettings: @escaping () -> Void = {}, onReset: @escaping () -> Bool = { false }, completedWishID: String? = nil) {
        self.returnPresentationID = returnPresentationID
        self.completedWishID = completedWishID
        _collectionRequested = collectionRequested
        self.onEnterAttachedMode = onEnterAttachedMode
        self.onEnterWishlistMode = onEnterWishlistMode
        self.onOpenHostSettings = onOpenHostSettings
        self.onReset = onReset
        self.connectedDeviceName = connectedDeviceName
        self.onConnectDeviceRequested = onConnectDeviceRequested
        self.store = store ?? MemoryStore()
        self.onSettingsRequested = onSettingsRequested
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                HomeWorldView(memories: store.visibleMemories, favoriteMemories: store.homeFavoriteMemories,
                              isPlaying: homeIsVisible,
                              showsCompletedMemory: store.latestHomeMemory != nil,
                              background: background,
                              onOpenCollection: {
                                  openFavoriteGallery()
                              }, onSelectMemory: selectMemory,
                              onSelectFavorite: { openFavoriteGallery(startingAt: $0.id) })
                VStack {
                    Image("YangpacaneFlatLogo").resizable().scaledToFit()
                        .frame(width: landscape ? 154 : geo.size.width * 0.37, height: landscape ? 40 : geo.size.width * 0.13)
                        .scaleEffect(1.15)
                        .offset(x: landscape ? 0 : geo.size.width * 7 / 402)
                        .padding(.top, 0)
                        .allowsHitTesting(false).accessibilityLabel("양파카네")
                    Spacer()
                }
                .padding(.top, landscape ? 12 : max(geo.safeAreaInsets.top + 8, geo.size.height * 0.073))
                HomeMenuView(compact: landscape,
                             topInset: landscape ? 8 : max(geo.safeAreaInsets.top + 10, geo.size.height * 0.076),
                             bottomInset: max(geo.safeAreaInsets.bottom, 20) + 22,
                             memoryCount: store.visibleMemories.count,
                             onWishlist: openWishlist,
                             onSettings: openSettings, onCollection: openCollection)
                HomeSpeechBubblePlacement(size: geo.size) { width in
                    Group {
                        // The portrait return overlay owns the active guide bubble.
                        if returnJourney.step == .poof || (returnJourney.isActive && !landscape) {
                            EmptyView()
                        } else if [.wishlist, .wishGuide, .attachment].contains(returnJourney.step) {
                            WishSpeechBubbleView(wish: currentWish, message: currentWishMessage, onOpen: openWishGuide)
                        } else if returnJourney.isActive {
                            TutorialThoughtBubbleView(second: returnJourney.step != .returned,
                                onNext: advanceThought)
                        } else if let memory = store.latestHomeMemory {
                            LatestMemoryBubbleView(memory: memory, width: width,
                                onSelectMemory: selectMemory)
                        }
                    }
                    .allowsHitTesting(!returnJourney.isActive)
                    .accessibilityHidden(returnJourney.isActive)
                }
                if returnJourney.isActive && selectedMemory == nil && !collection && !wishlistGuide && !wishlistAttachmentGuide && !landscape {
                    HomeReturnTutorialOverlay(step: returnJourney.step, size: geo.size,
                        topInset: max(geo.safeAreaInsets.top + 10, geo.size.height * 0.076),
                        memories: store.visibleMemories, background: background,
                        onPoofFinished: { returnJourney.animationFinished() },
                        onNextThought: advanceThought,
                        onOpenMemory: { if let memory = store.recent { selectMemory(memory) } },
                        onOpenCabinet: openCollection,
                        wish: currentWish, wishMessage: currentWishMessage, onOpenWish: openWishGuide)
                }
                if wishlistAttachmentGuide {
                    AttachmentGuideView(showsStoryBackground: false, onBack: returnJourney.step == .attachment ? nil : {
                        wishlistAttachmentGuide = false
                        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishIDKey)
                        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishPerformanceKey)
                        returnJourney.returnedToWish()
                        wishlist = true
                    }, onAttached: enterAttachedFromWish)
                }
                // TEMP-ONBOARDING-DEBUG
                #if DEBUG
                if returnJourney.isActive && selectedMemory == nil && !collection && !wishlistGuide && !wishlistAttachmentGuide && !landscape {
                    OnboardingDebugNextButton {
                        switch returnJourney.step {
                        case .poof: returnJourney.animationFinished()
                        case .returned, .saveMemory: advanceThought()
                        case .orb:
                            if let memory = store.recent { selectMemory(memory) }
                            else { returnJourney.openedMemory(); returnJourney.closedMemory() }
                        case .cabinet: openCollection()
                        case .wishlist: openWishGuide()
                        default: break
                        }
                    }.padding(.bottom, max(geo.safeAreaInsets.bottom, 20) + 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                #endif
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
        .overlay {
            if showsEmptyFavorites {
                EmptyFavoriteGuideView { showsEmptyFavorites = false }
            } else if let favoriteGalleryID {
                FavoriteOrbGalleryView(memories: store.favoriteMemories, initialID: favoriteGalleryID) {
                    self.favoriteGalleryID = nil
                }
            }
        }
        .fullScreenCover(isPresented: $collection, onDismiss: {
            returnJourney.closedCabinet()
            if returnJourney.step == .wishlist { showsCompletedMemory = false }
        }) {
            NavigationStack { CollectionView(store: store, onClose: { collection = false }) }.tint(Palette.orange)
                // TEMP-ONBOARDING-DEBUG
                #if DEBUG
                .overlay(alignment: .bottom) {
                    if returnJourney.step == .collection {
                        OnboardingDebugNextButton { collection = false }.padding(.bottom, 35)
                    }
                }
                #endif
        }
        .fullScreenCover(isPresented: $wishlist, onDismiss: {
            if pendingWishlistAttachment {
                pendingWishlistAttachment = false
                UserDefaults.standard.set(selectedWishID, forKey: AppPreferences.pendingWishIDKey)
                UserDefaults.standard.set(pendingWishlistPerformance, forKey: AppPreferences.pendingWishPerformanceKey)
                pendingWishlistPerformance = false
                returnJourney.startedAttachment()
                wishlistAttachmentGuide = true
            }
        }) {
            WishlistView(completedIDs: store.completedWishIDs, memories: store.visibleMemories,
                onSelectMemory: { memory in
                    wishlist = false
                    selectMemory(memory)
                }, onPlayPerformance: { wish in
                    selectedWishID = wish.id
                    pendingWishlistPerformance = true
                    pendingWishlistAttachment = true
                    wishlist = false
                }, onClose: { wishlist = false }) { wish in
                selectedWishID = wish.id
                pendingWishlistPerformance = false
                showsCompletedMemory = false
                pendingWishlistAttachment = true
                wishlist = false
            }
        }
        .appOverlay(isPresented: $wishlistGuide) {
            WishlistGuideView(message: currentWishMessage, onClose: {
                wishlistGuide = false
                returnJourney.closedWish()
            }) {
                if let wish = currentWish {
                    selectedWishID = wish.id
                    UserDefaults.standard.set(wish.id, forKey: AppPreferences.pendingWishIDKey)
                    UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishPerformanceKey)
                }
                wishlistGuide = false
                returnJourney.startedAttachment()
                wishlistAttachmentGuide = true
            }
            // TEMP-ONBOARDING-DEBUG
            #if DEBUG
            .overlay(alignment: .bottom) {
                if returnJourney.step == .wishGuide {
                    OnboardingDebugNextButton {
                        if let wish = currentWish {
                            selectedWishID = wish.id
                            UserDefaults.standard.set(wish.id, forKey: AppPreferences.pendingWishIDKey)
                        }
                        wishlistGuide = false
                        returnJourney.startedAttachment()
                        wishlistAttachmentGuide = true
                    }.padding(.bottom, 35)
                }
            }
            #endif
        }
        .fullScreenCover(isPresented: $settings, onDismiss: {
            if pendingConnection { pendingConnection = false; onConnectDeviceRequested?() }
            if pendingHostSettings { pendingHostSettings = false; onOpenHostSettings() }
            if pendingInteraction { pendingInteraction = false; onEnterAttachedMode() }
        }) {
            SettingsView(connectedDeviceName: connectedDeviceName, onConnectDeviceRequested: { pendingConnection = true; settings = false },
                         onClose: { settings = false }, onHostSettings: { pendingHostSettings = true; settings = false },
                         onStartInteraction: { pendingInteraction = true; settings = false }, onReset: onReset)
        }
        .accessibilityHidden(showsWishCompletion)
        .overlay {
            if showsWishCompletion, let wishID = completedWishID {
                WishlistCompletionOverlay(wishID: wishID) {
                    showsWishCompletion = false
                    wishlist = true
                }
                .transition(.opacity)
            }
        }
        .memoryDetailPopup(store: store, selection: $selectedMemory, allowsBrowsing: false)
        // TEMP-ONBOARDING-DEBUG
        #if DEBUG
        .overlay(alignment: .bottom) {
            if returnJourney.step == .memory && selectedMemory != nil {
                OnboardingDebugNextButton { selectedMemory = nil }.padding(.bottom, 35)
            }
        }
        #endif

        .onAppear {
            AppTypography.register()
            showsCompletedMemory = store.recentMemory() != nil
            if completedWishID != nil { returnJourney.finish() }
            if let id = returnPresentationID, handledReturnID != id {
                handledReturnID = id
                if completedWishID != nil {
                    returnJourney.finish()
                    showsWishCompletion = true
                } else { returnJourney.begin() }
            }
            if collectionRequested { collection = true; collectionRequested = false }
            // TEMP-ONBOARDING-DEBUG
            #if DEBUG
            if UserDefaults.standard.bool(forKey: OnboardingDebug.skipHomeGuideKey) {
                returnJourney.finish()
                UserDefaults.standard.removeObject(forKey: OnboardingDebug.skipHomeGuideKey)
            }
            #endif
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let value = args.first(where: { $0.hasPrefix("--home-background=") })?.split(separator: "=").last,
               let style = HomeBackgroundStyle(rawValue: String(value)) { backgroundRaw = style.rawValue }
            if args.contains("--preview-collection") { collection = true }
            if args.contains("--preview-wishlist") { wishlist = true }
            if args.contains("--preview-wishlist-guide") { wishlistGuide = true }
            if args.contains("--preview-wishlist-attachment") { wishlistAttachmentGuide = true }
            if args.contains("--preview-settings") { settings = true }
            if args.contains("--preview-memory-bubble") { showsCompletedMemory = true }
            if args.contains("--preview-landscape") {
                Task { @MainActor in
                    // Preview only: wait for the window and any settings sheet to appear.
                    try? await Task.sleep(for: .seconds(1))
                    onEnterAttachedMode()
                }
            }
            if args.contains("--preview-return-onboarding") { returnJourney.begin() }
            if args.contains("--preview-return-orb") || args.contains("--preview-return-memory") || args.contains("--preview-return-cabinet") || args.contains("--preview-return-wishlist") {
                returnJourney.begin(); returnJourney.animationFinished()
                returnJourney.nextThought(hasMemoryGuide: true); returnJourney.nextThought(hasMemoryGuide: true)
                if args.contains("--preview-return-memory"), let memory = store.recent { selectMemory(memory) }
                if args.contains("--preview-return-cabinet") || args.contains("--preview-return-wishlist") {
                    returnJourney.openedMemory(); returnJourney.closedMemory()
                }
                if args.contains("--preview-return-wishlist") {
                    returnJourney.openedCabinet(); returnJourney.closedCabinet()
                    showsCompletedMemory = false
                }
            }
            if args.contains("--preview-home") && !args.contains("--preview-return-onboarding") {
                returnJourney.finish()
            }
            if args.contains("--preview-favorites") {
                returnJourney.finish()
                openFavoriteGallery()
            }
            if args.contains("--preview-attached") { store.lastDetachedAt = Date() }
            if args.contains("--preview-journal") {
                selectedMemory = store.recent
            }
            #endif
        }
        .onChange(of: returnPresentationID) { _, id in
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-home") { return }
            #endif
            guard let id, handledReturnID != id else { return }
            handledReturnID = id
            showsCompletedMemory = store.recentMemory() != nil
            if completedWishID != nil {
                returnJourney.finish()
                showsWishCompletion = true
            } else { returnJourney.begin() }
        }
        .onChange(of: wishlistGuide) { _, isPresented in
            if !isPresented { returnJourney.closedWish() }
        }
        .onChange(of: selectedMemory?.id) { _, memoryID in
            if memoryID == nil { returnJourney.closedMemory() }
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
    private var needsMemoryTutorial: Bool {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-return-onboarding") { return store.recent != nil }
#endif
        return hasStartedTutorial && !hasCompletedMemoryGuide && store.recent != nil
    }

    private func selectMemory(_ memory: Memory) {
        returnJourney.openedMemory()
        selectedMemory = memory
    }

    private func openFavoriteGallery(startingAt memoryID: String? = nil) {
        guard let first = store.favoriteMemories.first else {
            showsEmptyFavorites = true
            return
        }
        favoriteGalleryID = memoryID ?? first.id
    }

    private func openCollection() {
        if returnJourney.step == .cabinet {
            returnJourney.openedCabinet()
        }
        collection = true
    }

    private func openWishGuide() {
        returnJourney.openedWish()
        showsCompletedMemory = false
        wishlistGuide = true
    }

    private func enterAttachedFromWish() {
        if returnJourney.step == .attachment {
            returnJourney.finishedAttachment()
            hasCompletedMemoryGuide = true
        }
        wishlistAttachmentGuide = false
        onEnterWishlistMode(selectedWishID)
    }

    private func advanceThought() {
        returnJourney.nextThought(hasMemoryGuide: needsMemoryTutorial)
    }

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
        scenePhase == .active && !showsEmptyFavorites && favoriteGalleryID == nil && !decorativeScenesPaused && !returnJourney.isActive && !collection && !wishlist && !wishlistGuide && !wishlistAttachmentGuide && !settings && !showsWishCompletion && selectedMemory == nil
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
