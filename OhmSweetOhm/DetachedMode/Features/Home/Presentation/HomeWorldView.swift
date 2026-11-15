import SwiftUI

/// World-space geometry stays independent of menus, bubbles and popup presentation.
struct HomeWorldView: View {
    static let worldShift: CGFloat = 368
    let memories: [Memory]
    let favoriteMemories: [Memory]
    let isPlaying: Bool
    let showsCompletedMemory: Bool
    let background: HomeBackgroundStyle
    let onOpenCollection: () -> Void
    let onSelectMemory: (Memory) -> Void
    let onSelectFavorite: (Memory) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                let scale = landscape ? geo.size.height / 1000 : max(geo.size.width / 852, geo.size.height / 1846)
                let ox = landscape ? geo.size.width * 0.55 - 426 * scale : (geo.size.width - 852 * scale) / 2
                // Character and main orb share a scaled offset from the background artwork.
                let stageOy = landscape ? geo.size.height * 0.88 - CharacterPlacement.homeGroundY * scale : (geo.size.height - 1846 * scale) / 2 + HomeWorldView.worldShift * scale
                let oy = stageOy - (!landscape ? HomeWorldView.worldShift * scale : 0)
                // Fill any area outside the background artwork.
                background.sky
                Image(background.asset).resizable()
                    .frame(width: 852 * scale, height: 1846 * scale)
                    .position(x: ox + 426 * scale, y: oy + 923 * scale)
                    .accessibilityHidden(true)
                LinearGradient(colors: [.white.opacity(0.02), .clear, .clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
                Button(action: onOpenCollection) { Color.clear.contentShape(Rectangle()) }
                    .frame(width: background.cabinetFrame.width * scale, height: background.cabinetFrame.height * scale)
                    .position(x: ox + background.cabinetFrame.midX * scale, y: oy + background.cabinetFrame.midY * scale)
                    .accessibilityLabel("구슬 수납장으로 가기")
                    .accessibilityIdentifier("memoryCabinet")
                Text("최애 구슬")
                    .font(.jua(size: 28 * scale)).foregroundStyle(Color(red: 1, green: 0.56, blue: 0.25))
                    .position(x: ox + 219 * scale - 4, y: oy + 1098 * scale + 1)
                    .accessibilityHidden(true)
                ForEach(0..<4, id: \.self) { index in
                    if index < favoriteMemories.count {
                        let memory = favoriteMemories[index]
                        Button { onSelectFavorite(memory) } label: {
                            MainMemoryOrbView(photo: MemoryPhotoStorage.image(for: memory), showsPhoto: true, isPlaying: false)
                        }
                        .frame(width: 100 * scale, height: 107 * scale)
                        .position(x: ox + background.shelfCenter(index).x * scale, y: oy + background.shelfCenter(index).y * scale)
                        .accessibilityLabel("최애 구슬: \(memory.title)")
                        .accessibilityIdentifier("favoriteMemoryOrb-\(index)")
                    } else {
                        MainMemoryOrbView(photo: nil, showsPhoto: false, isPlaying: false)
                            .frame(width: 100 * scale, height: 107 * scale)
                            .position(x: ox + background.shelfCenter(index).x * scale, y: oy + background.shelfCenter(index).y * scale)
                            .allowsHitTesting(false)
                    }
                }
                CharacterStageView(scale: scale, ox: ox, oy: stageOy + background.characterOffsetY * scale, memories: memories,
                                   isPlaying: isPlaying,
                                   showsCompletedMemory: showsCompletedMemory)
                if let memory = Memory.latestCreated(in: memories) {
                    Button { onSelectMemory(memory) } label: { Color.clear.contentShape(Ellipse()) }
                        .frame(width: CharacterPlacement.orbWidth * scale, height: CharacterPlacement.orbHeight * scale)
                        .position(x: ox + (CharacterPlacement.homeX + CharacterPlacement.orbOffsetX) * scale + CharacterPlacement.orbHorizontalOffset,
                                  y: stageOy + (CharacterPlacement.homeGroundY + CharacterPlacement.orbOffsetY) * scale + CharacterPlacement.orbVerticalOffset)
                        .accessibilityLabel("최근 기억 구슬: \(memory.title)")
                        .accessibilityIdentifier("mainMemoryOrb")
                }
            }
        }
    }
}

/// Empty shelf guidance uses the type sizes supplied in the Figma reference.
struct EmptyFavoriteGuideView: View {
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.8)
                    .contentShape(Rectangle())
                Text("구슬 보관함의 구슬에\n좋아요를 눌러 전시해보세요")
                    .font(.jua(size: 25))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .frame(width: geo.size.width - 40)
                    .position(x: geo.size.width / 2, y: geo.size.height * 273 / 874 + 20)
                Image("CabinetEmpty")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200 * geo.size.width / 402)
                    .accessibilityLabel("텅... 최애 구슬이 없어요")
                    .position(x: geo.size.width / 2, y: geo.size.height * 439 / 874 + 20)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: geo.size.width - 40, y: geo.size.height * 86 / 874 + 20)
                .accessibilityLabel("최애 구슬 안내 닫기")
                .accessibilityIdentifier("closeEmptyFavoriteGuide")
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
    }
}

/// A page per favorite, reusing the same photograph and glass as the home shelf.
struct FavoriteOrbGalleryView: View {
    let memories: [Memory]
    let onClose: () -> Void
    @State private var selectedID: String

    init(memories: [Memory], initialID: String, onClose: @escaping () -> Void) {
        self.memories = memories
        self.onClose = onClose
        _selectedID = State(initialValue: initialID)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.9).contentShape(Rectangle())
                Label("최애 구슬", systemImage: "heart.fill")
                    .font(.jua(size: 14))
                    .foregroundStyle(Color(red: 1, green: 0.45, blue: 0))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Color(red: 1, green: 0.95, blue: 0.87), in: Capsule())
                    .position(x: geo.size.width / 2, y: geo.size.height * 251 / 874)
                TabView(selection: $selectedID) {
                    ForEach(memories) { memory in
                        MainMemoryOrbView(photo: MemoryPhotoStorage.image(for: memory),
                                          showsPhoto: true, isPlaying: false)
                            .frame(width: geo.size.width * 0.66, height: geo.size.width * 0.75)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .tag(memory.id)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("최애 구슬: " + memory.title)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: min(geo.size.width * 0.80, geo.size.height * 0.48))
                .position(x: geo.size.width / 2, y: geo.size.height * 435 / 874)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(Array(memories.enumerated()), id: \.element.id) { index, memory in
                                Button {
                                    withAnimation { selectedID = memory.id }
                                } label: {
                                    Circle()
                                        .fill(selectedID == memory.id ? Color(red: 1, green: 0.45, blue: 0) : Color.white)
                                        .frame(width: 8, height: 8)
                                        .frame(width: 24, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(memory.id)
                                .accessibilityLabel("최애 구슬 \(index + 1) / \(memories.count)")
                                .accessibilityAddTraits(selectedID == memory.id ? [.isSelected] : [])
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                    .onChange(of: selectedID) { _, id in
                        withAnimation { proxy.scrollTo(id, anchor: .center) }
                    }
                    .onAppear { proxy.scrollTo(selectedID, anchor: .center) }
                }
                .frame(width: min(CGFloat(memories.count) * 24 + 16, geo.size.width - 48), height: 44)
                .position(x: geo.size.width / 2, y: geo.size.height * 629 / 874)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: geo.size.width - 40, y: geo.size.height * 86 / 874)
                .accessibilityLabel("최애 구슬 닫기")
                .accessibilityIdentifier("closeFavoriteGallery")
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
    }
}
