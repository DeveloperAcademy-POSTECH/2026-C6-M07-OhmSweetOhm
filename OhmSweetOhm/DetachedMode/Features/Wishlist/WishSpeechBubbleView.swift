import SwiftUI

struct WishSpeechBubbleView: View {
    let wish: WarpWish?
    let message: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 16) {
                Text("양파카의 위시리스트")
                    .font(.jua(size: 17)).foregroundStyle(.white)
                    .padding(.horizontal, 13).padding(.vertical, 9)
                    .background(Color(red: 1, green: 0.45, blue: 0), in: Capsule())
                    .padding(.top, -18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(message)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.jua(size: 16))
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
        .accessibilityValue(message)
        .accessibilityHint("오늘의 위시리스트 안내를 엽니다")
        .accessibilityIdentifier("homeWishBubble")
    }
}
