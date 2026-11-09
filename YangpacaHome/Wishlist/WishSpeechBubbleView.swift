import SwiftUI

struct WishSpeechBubbleView: View {
    let wish: WarpWish?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 16) {
                Text("양파카의 위시리스트")
                    .font(.jua(size: 17)).foregroundStyle(.white)
                    .padding(.horizontal, 13).padding(.vertical, 9)
                    .background(Color(red: 1, green: 0.45, blue: 0), in: Capsule())
                    .padding(.top, -18)
                Text("~!@#!~!@#$!~\n" + (wish?.question ?? "오늘은 어떤 즐거움이 있을까?") + "\n" + (wish?.thought ?? "다음에 만나면 함께 찾아보고 싶어."))
                    .font(.jua(size: 16)).lineSpacing(3)
                    .lineLimit(3).truncationMode(.tail)
                    .padding(.horizontal, 16)
                HStack { Spacer(); Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Palette.settingsIcon) }
                    .padding(.trailing, 10)
            }
            .padding(.horizontal, 15).padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.setting.opacity(0.86), in: RoundedRectangle(cornerRadius: 30))
            .contentShape(Rectangle())
        }
        .foregroundStyle(Palette.ink).buttonStyle(.plain)
        .accessibilityLabel("양파카의 위시리스트, \(wish?.title ?? "새로운 즐거움 찾기")")
        .accessibilityHint("오늘의 위시리스트를 엽니다")
        .accessibilityIdentifier("homeWishBubble")
    }
}
