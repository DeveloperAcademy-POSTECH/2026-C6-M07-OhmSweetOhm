import SwiftUI

/// White text with an orange outline, rendered as text rather than an image.
struct WishlistOutlinedQuestion: View {
    var unit: CGFloat = 1

    var body: some View {
        ZStack {
            ForEach(0..<16, id: \.self) { index in
                let angle = Double(index) * .pi / 8
                Text("?")
                    .foregroundStyle(WishlistStyle.orange)
                    .offset(x: cos(angle) * 1.5 * unit, y: sin(angle) * 1.5 * unit)
            }
            Text("?")
                .foregroundStyle(.white)
        }
        .font(.jua(size: 28 * unit))
        .accessibilityHidden(true)
    }
}

#Preview("테두리 물음표") {
    WishlistOutlinedQuestion(unit: 3)
        .padding(30)
        .background(WishlistStyle.peach)
}
