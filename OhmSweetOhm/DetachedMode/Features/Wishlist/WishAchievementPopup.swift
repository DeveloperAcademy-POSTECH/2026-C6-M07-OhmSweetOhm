import SwiftUI

struct WishAchievementPopup: View {
    let memory: Memory
    let onClose: () -> Void
    let onWishlist: () -> Void
    let onCollection: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 64, 420, (geometry.size.height - 80) / 1.70)
            let height = width * 1.70
            ZStack {
                PopupPaper()
                VStack(alignment: .leading, spacing: 0) {
                    Text("달성한 위시리스트")
                        .font(.jua(size: width * 0.065)).foregroundStyle(Palette.orange)
                        .padding(.top, width * 0.18)
                    Text("양파카가 이 위시리스트를 달성했어요!")
                        .font(.system(size: width * 0.037)).foregroundStyle(Palette.ink)
                        .padding(.top, 10)
                    Spacer(minLength: 12)
                    VStack(spacing: 12) {
                        OrbView(memory: memory)
                            .frame(width: width * 0.34, height: width * 0.34)
                        Text(memory.date, format: .dateTime.month().day().weekday(.wide))
                            .font(.system(size: width * 0.035)).foregroundStyle(Palette.ink)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 12)
                    Text("위시리스트를 달성해서\n양파카가 춤을 출 수 있게 되었어요")
                        .font(.jua(size: width * 0.048)).lineSpacing(5)
                        .foregroundStyle(Palette.orange)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 16)
                    action("양파카 위시리스트 보기", background: Palette.orange, foreground: .white,
                           identifier: "achievementOpenWishlist", onTap: onWishlist)
                    action("기억이 저장된 구슬보기", background: Color(red: 1, green: 0.88, blue: 0.82), foreground: Palette.ink,
                           identifier: "achievementOpenSpecialOrbs", onTap: onCollection)
                        .padding(.top, 8).padding(.bottom, width * 0.09)
                }
                .padding(.horizontal, width * 0.105)
                PageIconButton(symbol: "xmark", label: "달성한 위시리스트 닫기",
                    identifier: "closeWishAchievement", action: onClose)
                    .foregroundStyle(Palette.settingsIcon)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(12)
            }
            .frame(width: width, height: height)
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape, onClose)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func action(_ title: String, background: Color, foreground: Color,
                        identifier: String, onTap: @escaping () -> Void) -> some View {
        Button(title, action: onTap)
            .font(.jua(size: 15)).foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(background, in: Capsule())
            .accessibilityIdentifier(identifier)
    }
}
