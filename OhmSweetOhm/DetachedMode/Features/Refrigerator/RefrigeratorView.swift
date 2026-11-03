import SwiftUI

struct RefrigeratorView: View {
    var onShowEyes: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var seedStore: SeedStore
    @State private var selectedSeedID: UUID?
    @State private var showsSnackArchive = false
    @State private var isPreparingSelectedSnack = false
    @State private var lastFedSnack: SnackKind?
    @State private var feedingCount = 0
    @State private var risingMemories: [Seed] = []
    @State private var showsEmptyHelp = false
    @State private var showsAttachmentGuide = false
    @State private var characterStageFrame: CGRect = .zero
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName

    private var isEmpty: Bool { seedStore.availableSeeds.isEmpty }
    private var thoughtSnack: SnackKind? { selectedSeed?.snack ?? (isEmpty ? .carrot : nil) }

    private var selectedSeed: Seed? {
        if isPreparingSelectedSnack {
            return seedStore.availableSeeds.first { $0.id == selectedSeedID }
        }
        return seedStore.availableSeeds.first { $0.id == selectedSeedID } ?? seedStore.availableSeeds.last
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                GeometryReader { _ in
                    ZStack(alignment: .topTrailing) {
                        // Draw the recalled emotion and evidence behind the live character.
                        // The transparent RealityView keeps Yangpaca's face unobstructed.
                        if !showsSnackArchive, let memory = risingMemories.first {
                            FeedingMemoryAscensionView(seed: memory) {
                                risingMemories.removeAll { $0.id == memory.id }
                            }
                            .id(memory.id)
                        }

                        HomeCharacterView(runsInCircle: false, onFeed: feed, feedingTrigger: feedingCount)
                            .padding(.top, 46)
                            .padding(.horizontal, 20)

                        if let snack = thoughtSnack {
                            thoughtBubble(for: snack)
                                .padding(.trailing, 24)
                                .padding(.top, 24)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("selected-feeding-stage"))
                    } action: { characterStageFrame = $0 }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                GuidingMessageView(feedingGuidance, background: Colors.hintBackground)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, isPreparingSelectedSnack ? 24 : 40)

                if isEmpty {
                    EmptyRefrigeratorView(onPlayTogether: playTogether)
                        .frame(minHeight: 220, idealHeight: geometry.size.height * 0.27, maxHeight: 260)
                } else if isPreparingSelectedSnack {
                    SelectedSnackFeedingTray(seed: selectedSeed,
                                             onBrowse: { showsSnackArchive = true },
                                             onFeed: { if let seed = selectedSeed { _ = feed(seed.id) } },
                                             onDrop: { location in
                                                 guard let seed = selectedSeed else { return false }
                                                 let local = CGPoint(x: location.x - characterStageFrame.minX,
                                                                     y: location.y - characterStageFrame.minY)
                                                 guard SelectedSnackDropArea.rect(in: characterStageFrame.size).contains(local) else { return false }
                                                 return feed(seed.id)
                                             })
                        .zIndex(1)
                } else {
                    RefrigeratorSnackPicker(selectedSeedID: $selectedSeedID,
                                            onExpand: { showsSnackArchive = true }, onFeed: feed)
                        .frame(height: max(210, min(260, geometry.size.height * 0.27)))
                }
            }
            .coordinateSpace(name: "selected-feeding-stage")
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
        .allowsHitTesting(!showsAttachmentGuide)
        .accessibilityHidden(showsAttachmentGuide)
        .overlay {
            if showsAttachmentGuide {
                AttachmentGuideView(showsStoryBackground: false) {
                    guard showsAttachmentGuide else { return }
                    showsAttachmentGuide = false
                    dismiss()
                    onShowEyes()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && showsAttachmentGuide {
                InterfaceOrientationCoordinator.shared.enableRotation()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .sensoryFeedback(.success, trigger: feedingCount)
        .task(id: feedingCount) {
            guard feedingCount > 0 else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            lastFedSnack = nil
        }
        .fullScreenCover(isPresented: $showsSnackArchive) {
            SnackArchiveView(onPrepareFeeding: prepareFeeding)
        }
        .sheet(isPresented: $showsEmptyHelp) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Text("양파카와 함께 간식을 모아보세요")
                        .font(.title3.bold())
                    Text("휴대폰을 양파카에 부착하고 가로 화면에서 함께 놀아보세요. 이야기를 나누거나 손을 내밀고 이름을 부르는 교감으로 씨앗을 모을 수 있어요.")
                    Text("긍정적인 이야기는 양파, 부정적인 이야기는 건초, 상호작용은 당근이 돼요. 세 종류를 합해 하루 최대 10개를 만들 수 있어요.")
                    Spacer()
                }
                .foregroundStyle(Colors.Text.secondary)
                .padding(24)
                .navigationTitle("간식 모으는 방법")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") { showsEmptyHelp = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .accessibilityIdentifier("refrigerator-screen")
    }

    private var feedingGuidance: LocalizedStringKey {
        if isEmpty {
            return "당근 간식이 먹고 싶은 \(AppPreferences.normalizedPetName(petName))예요..."
        }
        if let lastFedSnack { return "\(lastFedSnack.title) 냠냠! 맛있게 먹었어요" }
        if isPreparingSelectedSnack, selectedSeed != nil { return "간식을 양파카에게 끌어다 주세요" }
        return "냉장고에서 간식을 선택할 수 있어요"
    }

    private func feed(_ id: UUID) -> Bool {
        guard !isPreparingSelectedSnack || selectedSeedID == id else { return false }
        guard let seed = seedStore.availableSeeds.first(where: { $0.id == id }),
              seedStore.consume(id) else { return false }
        lastFedSnack = seed.snack
        feedingCount += 1
        risingMemories.append(seed)
        return true
    }

    private func prepareFeeding(_ id: UUID) -> Bool {
        guard seedStore.availableSeeds.contains(where: { $0.id == id }) else { return false }
        selectedSeedID = id
        isPreparingSelectedSnack = true
        lastFedSnack = nil
        return true
    }

    private func playTogether() {
        showsAttachmentGuide = true
        InterfaceOrientationCoordinator.shared.enableRotation()
    }

    private var header: some View {
        HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.gray)
                        .frame(width: 44, height: 44)
                        .background(Colors.hintBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("홈으로 돌아가기")
            Spacer()
            if isEmpty {
                Button { showsEmptyHelp = true } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.gray)
                        .frame(width: 44, height: 44)
                        .background(Colors.hintBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("간식 모으는 방법")
                .accessibilityIdentifier("empty-refrigerator-help")
            }
        }
        .frame(height: 44)
    }

    private func thoughtBubble(for snack: SnackKind) -> some View {
        ZStack {
            Circle().frame(width: 80, height: 80).offset(y: -15)
            Circle().frame(width: 80, height: 80).offset(y: 15)
            Circle().frame(width: 80, height: 80).offset(x: -15)
            Circle().frame(width: 80, height: 80).offset(x: 15)
            Circle().frame(width: 27, height: 27).offset(x: -50, y: 57)
            Image(snack.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Colors.hintBackground)
        .frame(width: 112, height: 112)
        .compositingGroup()
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEmpty ? "먹고 싶은 간식: \(snack.title)" : "선택한 간식: \(snack.title)")
    }
}

#Preview {
    NavigationStack {
        RefrigeratorView()
            .environmentObject(SeedStore())
            .environmentObject(CharacterAssetStore())
    }
}
