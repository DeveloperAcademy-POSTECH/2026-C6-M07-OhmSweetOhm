import SwiftUI

/// Four wish orbs remain in place so completed memories and pending wishes can be browsed together.
struct WishlistView: View {
    let completedIDs: Set<String>
    var memories: [Memory] = []
    var onSelectMemory: (Memory) -> Void = { _ in }
    var onClose: () -> Void
    var onSelect: (WarpWish) -> Void = { _ in }
    @State private var showsHelp = false

    private let muted = Color(red: 107 / 255, green: 98 / 255, blue: 94 / 255)
    private let peach = Color(red: 255 / 255, green: 213 / 255, blue: 184 / 255)

    var body: some View {
        GeometryReader { geo in
            let topInset = max(geo.safeAreaInsets.top, 60)
            let headerHeight = topInset + geo.size.width * 0.46
            VStack(spacing: 0) {
                header(width: geo.size.width, height: headerHeight, topInset: topInset)
                    .frame(height: headerHeight).clipped()
                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 4),
                        alignment: .center, spacing: 36
                    ) {
                        ForEach(WarpWish.all) { wish in orb(wish) }
                    }
                    .padding(.horizontal, 32).padding(.top, geo.size.width * 0.14)
                    .padding(.bottom, max(24, geo.safeAreaInsets.bottom))
                    .frame(maxWidth: .infinity,
                           minHeight: max(0, geo.size.height - headerHeight), alignment: .top)
                }
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background {
                Image("HomeBackground").resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(y: -geo.size.width * 0.20).clipped()
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.light)
        .foregroundStyle(muted)
        .accessibilityAction(.escape, onClose)
        .alert("양파카 위시리스트", isPresented: $showsHelp) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("미달성 구슬을 누르면 위시리스트 수행 안내를 볼 수 있어요. 달성한 위시는 사진과 날짜가 담긴 구슬로 남아요.")
        }
    }

    private func header(width: CGFloat, height: CGFloat, topInset: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 16) {
                PageIconButton(symbol: "chevron.left", label: "홈으로 돌아가기",
                    identifier: "closeWishlist", fill: Palette.setting.opacity(0.5), action: onClose)
                Text("양파카 위시리스트").font(.jua(size: 25)).foregroundStyle(Palette.setting)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                PageIconButton(symbol: "questionmark.circle.fill", label: "위시리스트 도움말",
                    identifier: "wishlistHelp", fill: Palette.setting.opacity(0.5), symbolSize: 23) { showsHelp = true }
            }
            .foregroundStyle(Palette.navigationIcon)
            .padding(.horizontal, 16).padding(.top, topInset + 4)

            Image("YangpacaExpectation").resizable().scaledToFit()
                .frame(width: width * 0.36, height: width * 0.33)
                .position(x: width * 0.20, y: height - width * 0.10)
                .accessibilityHidden(true)
            Text("위시리스트를 이루면 기분이\n좋아진 양파카가 귀여운 행동을 해요")
                .font(.system(size: width * 0.03, weight: .medium)).lineSpacing(4)
                .lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .frame(width: width * 0.56, alignment: .leading)
                .background(Palette.setting, in: RoundedRectangle(cornerRadius: 18))
                .overlay(alignment: .bottomLeading) {
                    WishlistBubbleTail().fill(Palette.setting)
                        .frame(width: 28, height: 12).offset(x: 18, y: 9)
                }
                .position(x: width * 0.66, y: height - width * 0.18)
        }
    }

    private func completedMemory(for wish: WarpWish) -> Memory? {
        memories.filter { !$0.isExample && $0.isSpecial && $0.response == wish.id }
            .max { $0.date < $1.date }
    }

    private func orb(_ wish: WarpWish) -> some View {
        let memory = completedMemory(for: wish)
        let completed = completedIDs.contains(wish.id)
        return Button {
            if let memory { onSelectMemory(memory) }
            else if !completed { onSelect(wish) }
        } label: {
            VStack(spacing: 12) {
                GeometryReader { geometry in
                    let diameter = min(geometry.size.width, geometry.size.height)
                    ZStack {
                        if let memory {
                            OrbView(memory: memory, showsSpecialBadge: false)
                        } else {
                            Circle().fill(.white)
                            Image("MemoryOrbGlass").resizable().scaledToFit()
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Group {
                            if completed {
                                Image("WishAchievementBadge").resizable().scaledToFit()
                            } else {
                                Image(systemName: "sparkle")
                                    .font(.system(size: diameter * 0.22, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: diameter * 0.40, height: diameter * 0.40)
                                    .background(peach, in: Circle())
                            }
                        }
                        .frame(width: diameter * 0.40, height: diameter * 0.40)
                        .offset(x: 3, y: 3)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .accessibilityHidden(true)
                Group {
                    if let memory {
                        Text(memory.date, format: .dateTime.month().day())
                    } else {
                        Text(completed ? "달성" : "미달성")
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(completed ? muted : Palette.orange)
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(wish.title + (completed ? ", 달성" : ", 미달성"))
        .accessibilityHint(completed ? "달성한 기억을 엽니다" : "위시리스트 수행 안내를 엽니다")
        .accessibilityIdentifier("wishlistOrb-" + wish.id)
    }
}

private struct WishlistBubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: .zero)
            path.addQuadCurve(to: CGPoint(x: 0, y: rect.maxY), control: CGPoint(x: 8, y: rect.midY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: 0), control: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
