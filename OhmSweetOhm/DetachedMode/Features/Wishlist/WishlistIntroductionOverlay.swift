import SwiftUI
import UIKit

#Preview("위시리스트 첫 진입 안내") {
    WishlistIntroductionOverlay(onDismiss: {})
        .background {
            Image("WishlistBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
        .preferredColorScheme(.light)
}

/// A first-visit guide that also opens from the header's help button.
struct WishlistIntroductionOverlay: View {
    let onDismiss: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let unit = min(geometry.size.width / 404, geometry.size.height / 874)
            ZStack {
                Color.black.opacity(0.95)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                VStack(spacing: 40 * unit) {
                    Text("양파카가 나와 함께 하고싶은\n위시리스트를 적었어요")
                        .font(.jua(size: 24 * unit))
                        .lineSpacing(max(0, 24 * unit * 1.3 - (UIFont(name: "BMJUA", size: 24 * unit)?.lineHeight ?? 24 * unit)))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    WishlistGift(asset: "WishlistGiftOverlay")
                        .frame(width: 320 * unit, height: 320 * unit)
                        .accessibilityHidden(true)

                    Text("양파카의 위시리스트 달성을 도와주면\n특별한 개인기를 볼 수 있어요!")
                        .font(.system(size: 16).bold())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                }
                .frame(maxWidth: .infinity)
                .position(x: geometry.size.width / 2, y: geometry.size.height * 0.5 + 24 * unit)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 26 * unit, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48 * unit, height: 48 * unit)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("위시리스트 안내 닫기")
                .accessibilityIdentifier("closeWishlistIntroduction")
                .position(x: geometry.size.width - 40 * unit,
                          y: max(geometry.safeAreaInsets.top, 58 * unit) + 28 * unit)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDismiss)
    }

}
