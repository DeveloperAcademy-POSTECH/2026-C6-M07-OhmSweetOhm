import Foundation

/// A narrower lens and matching distance keep framing while softening perspective.
nonisolated enum SceneCameraStyle {
    static let fieldOfView: Float = 30
    static let characterFieldOfView: Float = 24

    static func distanceScale(from previousFieldOfView: Float, to fieldOfView: Float = fieldOfView) -> Float {
        tan(previousFieldOfView * .pi / 360) / tan(fieldOfView * .pi / 360)
    }
}
