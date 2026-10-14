import CoreGraphics

enum OSOFigmaLayerBlur {
    /// Figma and SwiftUI use different visual blur-kernel radius semantics.
    /// Calibrated against the exported Figma Final reference at 874×402.
    static let swiftUIRadiusFactor: CGFloat = 0.5

    static func radius(figmaRadius: CGFloat) -> CGFloat {
        figmaRadius * swiftUIRadiusFactor
    }
}
