import SwiftUI

struct WishlistTaskRow: View {
    let title: String
    let subtitle: String
    var done = false
    var unit: CGFloat = 1

    var body: some View {
        HStack(spacing: 15 * unit) {
            WishlistMilestone(symbol: "sparkle", active: done, unit: unit)
            VStack(alignment: .leading, spacing: 9 * unit) {
                Text(title).font(.system(size: 17 * unit, weight: .bold))
                Text(subtitle).font(.system(size: 14 * unit, weight: .medium))
                    .foregroundStyle(Color(red: 0.71, green: 0.68, blue: 0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 26 * unit)
            .padding(.top, 24)
            .frame(width: 282, height: 113, alignment: .topLeading)
            .overlay(RoundedRectangle(cornerRadius: 17 * unit).stroke(Color.black.opacity(0.075), lineWidth: 1))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "달성" : "진행 전")
    }
}
#Preview("진행 항목") {
    VStack(spacing: 17) {
        WishlistTaskRow(title: "눈을 마주보고 인사하기", subtitle: "처음 만나서 반가워!")
        WishlistTaskRow(title: "이름 불러주기", subtitle: "내 이름은 양파카야\n네 이름은 뭐야?", done: true)
    }.padding().foregroundStyle(WishlistStyle.ink)
}
