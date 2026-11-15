import SwiftUI

struct WishlistMilestone: View {
    var symbol: String? = nil
    var text = ""
    var active = false
    var unit: CGFloat = 1
    var body: some View {
        Group {
            if let symbol { Image(systemName: symbol) } else { Text(text) }
        }
        .font(.system(size: 15 * unit, weight: .bold)).foregroundStyle(.white)
        .frame(width: 26 * unit, height: 26 * unit)
        .background(active ? WishlistStyle.orange : Color(red: 1, green: 0.84, blue: 0.73), in: Circle())
        .frame(width: 31 * unit)
        .anchorPreference(key: WishlistMilestoneAnchors.self, value: .bounds) { [$0] }
    }
}
struct WishlistMilestoneAnchors: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] = []

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}
#Preview("단계 표시 · 달성 / 미달성") {
    HStack(spacing: 24) {
        WishlistMilestone(symbol: "sparkle", active: true)
        WishlistMilestone(symbol: "sparkle")
        WishlistMilestone(text: "1", active: true)
        WishlistMilestone(text: "1")
    }.padding()
}
