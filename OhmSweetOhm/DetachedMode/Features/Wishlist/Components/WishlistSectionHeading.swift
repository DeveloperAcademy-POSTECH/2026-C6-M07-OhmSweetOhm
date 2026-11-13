import SwiftUI

struct WishlistSectionHeading: View {
    let ordinal: String
    let subtitle: String
    var unit: CGFloat = 1

    var body: some View {
        HStack(spacing: 16 * unit) {
            Image("Wishlist").resizable().scaledToFit()
                .frame(width: 44 * unit, height: 48 * unit)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4 * unit) {
                Text(ordinal + " 위시리스트")
                    .font(.jua(size: 24 * unit)).foregroundStyle(WishlistStyle.orange)
                Text(subtitle)
                    .font(.system(size: 14 * unit, weight: .medium))
                    .foregroundStyle(Colors.Text.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}
#Preview("섹션 제목") {
    WishlistSectionHeading(ordinal: "첫번째", subtitle: "서로를 알아가기").padding()
}
