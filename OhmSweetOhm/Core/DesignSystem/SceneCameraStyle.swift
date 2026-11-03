import Foundation

/// A narrower lens and matching distance keep framing while softening perspective.
nonisolated enum SceneCameraStyle {
    static let fieldOfView: Float = 30

    static func distanceScale(from previousFieldOfView: Float) -> Float {
        tan(previousFieldOfView * .pi / 360) / tan(fieldOfView * .pi / 360)
    }
}
