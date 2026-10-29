// FigmaLayerBlur.swift
// 눈 디자인에서 쓰는 레이어 흐림 효과를 공통 View 수정자로 제공합니다.
// 흐림 반경과 불투명도는 원래 디자인을 맞추는 값입니다.

import CoreGraphics

enum FigmaLayerBlur {
    /// Figma and SwiftUI use different visual blur-kernel radius semantics.
    /// Calibrated against the exported Figma Final reference at 874×402.
    static let swiftUIRadiusFactor: CGFloat = 0.5

    static func radius(figmaRadius: CGFloat) -> CGFloat {
        figmaRadius * swiftUIRadiusFactor
    }
}
