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

    func makeCoordinator(converter: CoordinateSpaceConverter) -> GardenTransformGestureDelegate {
        GardenTransformGestureDelegate()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let gesture = UIPinchGestureRecognizer()
        gesture.delegate = context.coordinator
        return gesture
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        onAction(recognizer)
    }
}

struct GardenRotationGesture: UIGestureRecognizerRepresentable {
    var onAction: (UIRotationGestureRecognizer) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> GardenTransformGestureDelegate {
        GardenTransformGestureDelegate()
    }

    func makeUIGestureRecognizer(context: Context) -> UIRotationGestureRecognizer {
        let gesture = UIRotationGestureRecognizer()
        gesture.delegate = context.coordinator
        return gesture
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIRotationGestureRecognizer, context: Context) {
        onAction(recognizer)
    }
}

/// Pinch and rotation can share the same two touches without enabling pan or taps.
final class GardenTransformGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIRotationGestureRecognizer)
            || (gestureRecognizer is UIRotationGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer)
    }
}
