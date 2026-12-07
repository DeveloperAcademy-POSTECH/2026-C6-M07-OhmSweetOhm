import Foundation

/// Calibration for the supplied home GIF, decoded onto a 640² canvas.
struct CharacterAnimationLayout {
    static let referenceHeight = 421.0
    static let footAnchor = 600.0
    static let stageUnit = 500.0 / 480
    static let idleSourceHeight = 502.0
    static let idleSourceFoot = 585.0
    static let idleStageScale = referenceHeight / idleSourceHeight * stageUnit

    let scale = referenceHeight / idleSourceHeight
    let verticalOffset = (footAnchor - idleSourceFoot) * (referenceHeight / idleSourceHeight)
}
