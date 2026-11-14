import SwiftUI

struct WishlistActionButton: View {
    var completed = false
    var isDisabled = false
    var identifier = ""
    var unit: CGFloat = 1
    var title: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title ?? (completed ? "달성한 기억 보러가기" : "위시리스트 도와주기"))
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46 * unit)
                .background(WishlistStyle.orange, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityIdentifier(identifier)
    }
}
#Preview("하단 버튼") {
    VStack(spacing: 16) {
        WishlistActionButton(action: {})
        WishlistActionButton(completed: true, action: {})
    }.padding()
}
