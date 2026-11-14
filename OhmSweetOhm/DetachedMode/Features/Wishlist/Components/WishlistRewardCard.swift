import SwiftUI

struct WishlistRewardCard: View {
    let number: Int
    var completed = false
    var unit: CGFloat = 1

    var body: some View {
        if number == 1 && completed {
            WishlistSingingRewardCard(unit: unit)
        } else {
            HStack(spacing: 15 * unit) {
                WishlistMilestone(text: "\(number)", active: completed, unit: unit)
                ZStack {
                    RoundedRectangle(cornerRadius: 17 * unit).fill(WishlistStyle.peach)
                    GeometryReader { geometry in
                        ZStack {
                            WishlistOutlinedQuestion(unit: unit)
                                .rotationEffect(.degrees(-15))
                                .position(x: geometry.size.width * 0.275, y: geometry.size.height * 0.35)
                            WishlistGift()
                                .frame(width: 58 * unit, height: 68 * unit)
                                .scaleEffect(1.5)
                                .position(x: geometry.size.width * 0.485, y: geometry.size.height * 0.50)
                            WishlistOutlinedQuestion(unit: unit)
                                .rotationEffect(.degrees(15))
                                .position(x: geometry.size.width * 0.69, y: geometry.size.height * 0.55)
                        }
                    }
                }
                .frame(height: 112 * unit)
                .accessibilityLabel(completed ? "선물 달성" : "위시리스트 달성 선물")
            }
        }
    }
}
#Preview("보상 카드") {
    WishlistRewardCard(number: 1).padding().frame(width: 380)
}
