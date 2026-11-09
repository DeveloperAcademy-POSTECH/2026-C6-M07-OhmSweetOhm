import SwiftUI

enum AppLayout {
    static let pageInset: CGFloat = 22
    static let contentInset: CGFloat = 24
    static let sectionSpacing: CGFloat = 24
    static let cornerRadius: CGFloat = 27
    static let controlSize: CGFloat = 44
    static let popupAnimation = Animation.easeOut(duration: 0.18)
    static let pageTitle = Font.system(size: 27, weight: .bold, design: .rounded)
}

/// Shared accessible close/back control, with an optional circular fill.
struct PageIconButton: View {
    let symbol: String
    let label: String
    let identifier: String
    var fill: Color = .clear
    var symbolSize: CGFloat = 17
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: symbolSize, weight: .semibold))
                .frame(width: AppLayout.controlSize, height: AppLayout.controlSize)
                .background(fill, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// The scrim never scales with the card. Animation is scoped to this presentation layer.
private struct AppOverlay<Modal: View>: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder var modal: () -> Modal

    func body(content: Content) -> some View {
        ZStack {
            content.accessibilityElement(children: .contain).accessibilityHidden(isPresented)
                ZStack {
                    if isPresented {
                        Color.black.opacity(0.68)
                            .ignoresSafeArea()
                            .onTapGesture { isPresented = false }
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        modal()
                            .accessibilityAddTraits(.isModal)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
                    }
                }
                .animation(reduceMotion ? nil : AppLayout.popupAnimation, value: isPresented)
        }
    }
}

extension View {
    func appOverlay<Modal: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Modal) -> some View {
        modifier(AppOverlay(isPresented: isPresented, modal: content))
    }
}

/// Decode the large popup PNG before its first presentation instead of during the transition.
@MainActor
enum ArtworkCache {
    private static var wishlist: UIImage?
    static var wishlistFrame: UIImage? { wishlist ?? UIImage(named: "WishlistPopupFrame") }

    static func prepareWishlist() async {
        guard wishlist == nil, let source = UIImage(named: "WishlistPopupFrame") else { return }
        wishlist = await source.byPreparingForDisplay() ?? source
    }
}

struct IllustratedCard<Content: View>: View {
    let size: CGSize
    let contentInsets: EdgeInsets
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(contentInsets)
            .frame(width: size.width, height: size.height)
            .background {
                if let image = ArtworkCache.wishlistFrame {
                    Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
                }
            }
    }
}
