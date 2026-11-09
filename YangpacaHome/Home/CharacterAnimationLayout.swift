import Foundation

/// Uniform per-clip calibration, shared by the GIF and its still fallback.
/// Source canvases are all 640², but their actual characters have different sizes.
/// Keep one constant transform per action so natural motion never resizes frame by frame.
struct CharacterAnimationLayout {
    static let referenceHeight = 421.0
    static let footAnchor = 600.0
    let scale: Double
    let verticalOffset: Double

    init(resource: String) {
        let sourceHeight: Double
        let sourceFoot: Double
        switch resource {
        case "BehaviorMurmur": (sourceHeight, sourceFoot) = (389, 604)
        case "BehaviorNeck": (sourceHeight, sourceFoot) = (334, 602)
        case "BehaviorPeek": (sourceHeight, sourceFoot) = (397, 600)
        case "BehaviorStretch": (sourceHeight, sourceFoot) = (406, 599)
        case "BehaviorWalk": (sourceHeight, sourceFoot) = (360, 602)
        default: (sourceHeight, sourceFoot) = (421, 601)
        }
        scale = Self.referenceHeight / sourceHeight
        verticalOffset = (Self.footAnchor - sourceFoot) * scale
    }
}
