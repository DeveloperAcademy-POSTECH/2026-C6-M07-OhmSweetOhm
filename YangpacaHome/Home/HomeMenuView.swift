import SwiftUI

/// Shared insets for the wishlist, settings and cabinet actions.
struct HomeMenuView: View {
    let compact: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let memoryCount: Int
    let onWishlist: () -> Void
    let onSettings: () -> Void
    let onCollection: () -> Void

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                icon("WishlistButton", label: "위시리스트", id: "openWishlistButton", action: onWishlist)
                Spacer(minLength: 0)
                PageIconButton(symbol: "gearshape.fill", label: "환경설정", identifier: "settingsButton",
                               fill: .white.opacity(0.50), symbolSize: 24, action: onSettings)
                    .foregroundStyle(Palette.ink)
            }
            Spacer()
            HStack {
                icon("CabinetButton", label: "구슬 수납장, \(memoryCount)개의 기억", id: "openCabinetButton",
                     compact: false, action: onCollection)
                Spacer()
            }
        }
        .padding(EdgeInsets(top: topInset, leading: 14, bottom: bottomInset, trailing: 14))
    }

    private func icon(_ asset: String, label: String, id: String, compact: Bool? = nil, action: @escaping () -> Void) -> some View {
        let compact = compact ?? self.compact
        return Button(action: action) {
            StickerIconView(asset: asset, width: compact ? 64 : 84)
                .frame(width: compact ? 78 : 92, height: compact ? 64 : 84)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier(id)
    }
}
