import SwiftUI

struct WishlistHeaderButton: View {
    let symbol: String
    let label: String
    let id: String
    var unit: CGFloat = 1
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 23 * unit, weight: .bold))
                .foregroundStyle(Color(red: 0.91, green: 0.49, blue: 0.19))
                .frame(width: 48 * unit, height: 48 * unit)
                .background(.white.opacity(0.45), in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier(id)
    }
}
#Preview("헤더 버튼") {
    HStack(spacing: 24) {
        WishlistHeaderButton(symbol: "chevron.left", label: "뒤로", id: "back", action: {})
        WishlistHeaderButton(symbol: "questionmark", label: "도움말", id: "help", action: {})
    }.padding().background(WishlistStyle.peach)
}
