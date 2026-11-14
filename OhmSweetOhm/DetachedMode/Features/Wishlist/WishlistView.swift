import SwiftUI

struct WishlistView: View {
    let completedIDs: Set<String>
    var memories: [Memory] = []
    var onSelectMemory: (Memory) -> Void = { _ in }
    var onClose: () -> Void
    var onSelect: (WarpWish) -> Void = { _ in }
    @State private var showsHelp = false
    @State private var selectedGiftID: Int? = 0
    private var selectedIndex: Int { selectedGiftID ?? 0 }
    @AppStorage(AppPreferences.greetingWishStepsKey) private var greetingCompletedSteps = 0

    private var wish: WarpWish { WarpWish.all[selectedIndex] }
    private var displayedCompletedIDs: Set<String> {
        // Older greeting-only sessions do not complete the new three-step wish.
        greetingCompletedSteps >= 3 ? completedIDs : completedIDs.subtracting(["greeting"])
    }
    private var completed: Bool { displayedCompletedIDs.contains(wish.id) }
    private var memory: Memory? {
        memories.filter { !$0.isExample && $0.completedWishTitle != nil && $0.response == wish.id }.max { $0.date < $1.date }
    }
    private var ordinal: String { ["첫번째", "두번째", "세번째", "네번째"][selectedIndex] }

    var body: some View {
        GeometryReader { geo in
            let unit = min(geo.size.width, 600) / 404
            let headerHeight = min(geo.size.height * 0.381, 386 * unit)
            VStack(spacing: 0) {
                WishlistHeader(
                    selectedGiftID: $selectedGiftID, completedIDs: displayedCompletedIDs,
                    unit: unit, topInset: max(geo.safeAreaInsets.top, 58 * unit),
                    onClose: onClose, onHelp: { showsHelp = true }
                )
                .frame(height: headerHeight)
                ScrollView {
                    VStack(spacing: 0) {
                        WishlistSectionHeading(
                            ordinal: ordinal,
                            subtitle: selectedIndex == 0
                                ? "서로를 알아가기" : selectedIndex == 1 ? "지구인 좋아하는 것 알아내기" : wish.title,
                            unit: unit
                        )
                        .padding(.bottom, 48)
                        WishlistProgressList(
                            selectedIndex: selectedIndex, wish: wish, completed: completed,
                            greetingCompletedSteps: greetingCompletedSteps, unit: unit)
                        WishlistActionButton(
                            completed: completed, isDisabled: completed && memory == nil,
                            identifier: "wishlistOrb-" + wish.id, unit: unit
                        ) {
                            if completed, let memory { onSelectMemory(memory) } else if !completed { onSelect(wish) }
                        }
                        .padding(.top, 35 * unit)
                    }
                    .id(selectedIndex)
                    .padding(.horizontal, 37 * unit).padding(.top, 39 * unit)
                    .padding(.bottom, max(geo.safeAreaInsets.bottom, 36 * unit))
                }
                .background(
                    .white, in: UnevenRoundedRectangle(topLeadingRadius: 42 * unit, topTrailingRadius: 42 * unit)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 42 * unit, topTrailingRadius: 42 * unit))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Image("WishlistBackground")
                    .resizable()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea().preferredColorScheme(.light).foregroundStyle(WishlistStyle.ink)
        .accessibilityAction(.escape, onClose)
        .alert("양파카 위시리스트", isPresented: $showsHelp) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("선물을 눌러 위시리스트를 골라보세요. 도우러가기를 누르면 수행 안내를 볼 수 있어요. 달성한 위시리스트에서는 저장된 기억을 열 수 있어요.")
        }
    }

}

#Preview("위시리스트 전체 화면") {
    WishlistView(completedIDs: [], onClose: {})
}
