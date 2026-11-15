import SwiftUI

struct DetachedHomePresentation: View {
    var connectedDeviceName: String?
    var onConnectDeviceRequested: (() -> Void)?
    @ObservedObject private var store: MemoryStore
    var onEnterAttachedMode: () -> Void = {}
    var onStartStep1: () -> Void = {}
    var onEnterWishlistMode: (String) -> Void = { _ in }
    var onOpenHostSettings: () -> Void = {}
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorativeScenesPaused) private var decorativeScenesPaused
    @AppStorage(AppPreferences.hasStartedTutorialKey) private var hasStartedTutorial = false
    @AppStorage(AppPreferences.hasCompletedTutorialMemoryGuideKey) private var hasCompletedMemoryGuide = false
    let isStep1Return: Bool
    @EnvironmentObject private var diaryService: ObservationDiaryService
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
    @State private var pendingStep1 = false
    @State private var pendingOnboarding = false
    @State private var selectedMemory: Memory?
    private let background = HomeBackgroundStyle.skyWall
    @MainActor init(store: MemoryStore? = nil, returnPresentationID: UUID? = nil, isStep1Return: Bool = false, connectedDeviceName: String? = nil, onConnectDeviceRequested: (() -> Void)? = nil, onEnterAttachedMode: @escaping () -> Void = {}, onStartStep1: @escaping () -> Void = {}, onEnterWishlistMode: @escaping (String) -> Void = { _ in }, onOpenHostSettings: @escaping () -> Void = {}, onReset: @escaping () -> Bool = { false }, onShowOnboarding: @escaping () -> Void = {}, completedWishID: String? = nil) {
        self.isStep1Return = isStep1Return
        self.returnPresentationID = returnPresentationID
        self.completedWishID = completedWishID
        self.onEnterAttachedMode = onEnterAttachedMode
        self.onStartStep1 = onStartStep1
        self.onEnterWishlistMode = onEnterWishlistMode
        self.onOpenHostSettings = onOpenHostSettings
        self.onReset = onReset
        self.onShowOnboarding = onShowOnboarding
        #if SHARED_HOME_FLOW
        _returnJourney = State(initialValue: HomeReturnJourney(startingOnEntry: UserDefaults.standard.bool(forKey: AppPreferences.hasStartedTutorialKey)))
        #endif
        self.connectedDeviceName = connectedDeviceName
        self.onConnectDeviceRequested = onConnectDeviceRequested
        self.store = store ?? MemoryStore()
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
                        onRetryDiary: retryReturnDiary,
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
        }) {
            NavigationStack { CollectionView(store: store, onClose: { collection = false }) }.tint(Palette.orange)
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
        }
        .fullScreenCover(isPresented: $settings, onDismiss: {
            if pendingOnboarding { pendingOnboarding = false; onShowOnboarding() }
            if pendingConnection { pendingConnection = false; onConnectDeviceRequested?() }
            if pendingHostSettings { pendingHostSettings = false; onOpenHostSettings() }
            if pendingStep1 { pendingStep1 = false; onStartStep1() }
            if pendingInteraction { pendingInteraction = false; onEnterAttachedMode() }
        }) {
            SettingsView(connectedDeviceName: connectedDeviceName, onConnectDeviceRequested: { pendingConnection = true; settings = false },
                         onClose: { settings = false }, onHostSettings: { pendingHostSettings = true; settings = false },
                         onStartInteraction: { pendingInteraction = true; settings = false }, onStartStep1: { pendingStep1 = true; settings = false }, onReset: onReset, onShowOnboarding: { pendingOnboarding = true; settings = false })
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

        .onAppear {
            AppTypography.register()
            if completedWishID != nil { returnJourney.finish() }
            if let id = returnPresentationID, handledReturnID != id {
                handledReturnID = id
                if completedWishID != nil {
                    returnJourney.finish()
                    showsWishCompletion = true
                } else { beginReturnJourney() }
            }
        }
        .onChange(of: returnPresentationID) { _, id in
            guard let id, handledReturnID != id else { return }
            handledReturnID = id
            if completedWishID != nil {
                returnJourney.finish()
                showsWishCompletion = true
            } else { beginReturnJourney() }
        }
        .onChange(of: wishlistGuide) { _, isPresented in
            if !isPresented { returnJourney.closedWish() }
        }
        .onChange(of: selectedMemory?.id) { _, memoryID in
            if memoryID == nil { returnJourney.closedMemory() }
        }
        .task {
            await ArtworkCache.prepareWishlist()
        }
        .alert("저장 안내", isPresented: Binding(get: { store.storageError != nil }, set: { if !$0 { store.storageError = nil } })) {
            Button("확인") { store.storageError = nil }
        } message: { Text(store.storageError ?? "") }
    }
    private var needsMemoryTutorial: Bool {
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

    private func beginReturnJourney() {
        if isStep1Return { returnJourney.beginStep1() }
        else { returnJourney.begin() }
    }

    private func retryReturnDiary() {
        guard let memory = store.recent, let draft = store.diaryDraft(for: memory) else { return }
        diaryService.generate(draft, store: store)
    }

    private func advanceThought() {
        if returnJourney.step == .diary, store.recent?.hasSavedDiary != true { return }
        returnJourney.nextThought(hasMemoryGuide: needsMemoryTutorial)
    }

    private func openSettings() { settings = true }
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
