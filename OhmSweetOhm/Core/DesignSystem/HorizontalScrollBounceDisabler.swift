import SwiftUI
import UIKit

struct HorizontalScrollBounceDisabler: UIViewRepresentable {
    func makeUIView(context: Context) -> BounceDisablingView {
        BounceDisablingView()
    }

    func updateUIView(_ uiView: BounceDisablingView, context: Context) {
        uiView.disableBounceIfPossible()
    }

    final class BounceDisablingView: UIView {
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
                    return
                }
                ancestor = view.superview
            }
        }
    }
}
