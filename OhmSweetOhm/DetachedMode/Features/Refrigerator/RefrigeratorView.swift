import SwiftUI

struct RefrigeratorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var seedStore: SeedStore
    @State private var selectedSeedID: UUID?
    @State private var showsSnackArchive = false
    @State private var lastFedSnack: SnackKind?
    @State private var feedingCount = 0
    @State private var risingMemories: [Seed] = []

    private var selectedSeed: Seed? {
        seedStore.availableSeeds.first { $0.id == selectedSeedID } ?? seedStore.availableSeeds.last
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                ZStack(alignment: .topTrailing) {
                    HomeCharacterView(runsInCircle: false, onFeed: feed, feedingTrigger: feedingCount)
                        .padding(.top, 46)
                        .padding(.horizontal, 20)

                    thoughtBubble(for: selectedSeed?.snack ?? .carrot)
                        .padding(.trailing, 24)
                        .padding(.top, 24)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                GuidingMessageView(feedingGuidance, background: Colors.hintBackground)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 40)

                RefrigeratorSnackPicker(selectedSeedID: $selectedSeedID,
                                        onExpand: { showsSnackArchive = true }, onFeed: feed)
                    .frame(height: max(210, min(260, geometry.size.height * 0.27)))
            }
        }
        .background {
            GeometryReader { geometry in
                Image("RefrigeratorBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
        }
        .overlay {
            // Archive feeding waits until its cover closes before launching the memory.
            if !showsSnackArchive, let memory = risingMemories.first {
                FeedingMemoryAscensionView(seed: memory) {
                    risingMemories.removeAll { $0.id == memory.id }
                }
                .id(memory.id)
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
            SnackArchiveView(onFeed: feed)
        }
        .accessibilityIdentifier("refrigerator-screen")
    }

    private var feedingGuidance: LocalizedStringKey {
        if let lastFedSnack { return "\(lastFedSnack.title) 냠냠! 맛있게 먹었어요" }
        return "냉장고에서 간식을 선택할 수 있어요"
    }

    private func feed(_ id: UUID) -> Bool {
        guard let seed = seedStore.availableSeeds.first(where: { $0.id == id }),
              seedStore.consume(id) else { return false }
        lastFedSnack = seed.snack
        feedingCount += 1
        risingMemories.append(seed)
        return true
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
        .accessibilityLabel("선택한 간식: \(snack.title)")
    }
}

#Preview {
    NavigationStack {
        RefrigeratorView()
            .environmentObject(SeedStore())
            .environmentObject(CharacterAssetStore())
    }
}
