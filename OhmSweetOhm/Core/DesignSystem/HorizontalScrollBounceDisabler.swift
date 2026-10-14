import SwiftUI
import UIKit

struct HorizontalScrollBounceDisabler: UIViewRepresentable {
    var onResolve: ((UIScrollView) -> Void)?

    init(onResolve: ((UIScrollView) -> Void)? = nil) {
        self.onResolve = onResolve
    }

    func makeUIView(context: Context) -> BounceDisablingView {
        BounceDisablingView(onResolve: onResolve)
    }

    func updateUIView(_ uiView: BounceDisablingView, context: Context) {
        uiView.onResolve = onResolve
        uiView.disableBounceIfPossible()
    }

    final class BounceDisablingView: UIView {
        var onResolve: ((UIScrollView) -> Void)?

        init(onResolve: ((UIScrollView) -> Void)?) {
            self.onResolve = onResolve
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            disableBounceIfPossible()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            disableBounceIfPossible()
        }

        func disableBounceIfPossible() {
            var ancestor = superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView {
                    scrollView.bounces = false
                    scrollView.alwaysBounceHorizontal = false
                    if let onResolve {
                        DispatchQueue.main.async {
                            onResolve(scrollView)
                        }
                    }
                    return
                }
                ancestor = view.superview
            }
        }
    }
}
