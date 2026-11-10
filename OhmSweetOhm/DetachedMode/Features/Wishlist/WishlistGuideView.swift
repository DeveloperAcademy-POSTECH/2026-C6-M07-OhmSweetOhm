import SwiftUI

/// Today’s wish is a frontend guide; continuing never simulates a device connection.
struct WishlistGuideView: View {
    let message: String
    let onClose: () -> Void
    let onContinue: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 48, 420, (geometry.size.height - 64) / 1.55)
            let height = width * 1.55
            ZStack {
                PopupPaper()
                VStack(alignment: .leading, spacing: 0) {
                    Text("오늘의 위시리스트")
                        .font(.jua(size: 28)).foregroundStyle(Palette.orange)
                        .padding(.top, 44)
                    Text("피지컬 디바이스에 부착해서\n양파카의 위시리스트를 함께 달성해보세요")
                        .font(.jua(size: 16)).lineSpacing(4).padding(.top, 14)
                    Spacer(minLength: 8)
                    Group {
                        if reduceMotion { Image("AttachGuideStill").resizable().scaledToFit() }
                        else { CharacterGIFView(reduceMotion: false, isPlaying: true, resourceOverride: "AttachGuide") }
                    }
                        .frame(width: width * 0.64, height: width * 0.64 * 672 / 656)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    Text(message)
                        .font(.jua(size: width * 0.048))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) { Rectangle().fill(Palette.orange.opacity(0.22)).frame(height: 2) }
                    Button("위시리스트 도우러가기", action: onContinue)
                        .font(.jua(size: 18)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(Palette.orange, in: Capsule())
                        .accessibilityIdentifier("continueWishlistGuide")
                        .padding(.top, 26).padding(.bottom, 32)
                }.padding(.horizontal, 28)
                PageIconButton(symbol: "xmark", label: "부착 안내 닫기", identifier: "closeWishlistGuide", action: onClose)
                    .foregroundStyle(Palette.settingsIcon)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(8)
            }
            .frame(width: width, height: height)
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape, onClose)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
