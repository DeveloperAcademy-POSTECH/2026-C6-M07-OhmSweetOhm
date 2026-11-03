import SwiftUI
import UIKit

/// Explicit touch counts keep a two-finger pinch from also panning the garden.
struct GardenPanGesture: UIGestureRecognizerRepresentable {
    var onAction: (UIPanGestureRecognizer) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let gesture = UIPanGestureRecognizer()
        gesture.minimumNumberOfTouches = 1
        gesture.maximumNumberOfTouches = 1
        return gesture
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onAction(recognizer)
    }
}

struct GardenPinchGesture: UIGestureRecognizerRepresentable {
    var onAction: (UIPinchGestureRecognizer) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        UIPinchGestureRecognizer()
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        onAction(recognizer)
    }
}
