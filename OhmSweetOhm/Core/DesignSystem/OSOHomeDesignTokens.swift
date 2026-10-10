import SwiftUI

enum OSOHomeDesignTokens {
    static let hudEdgePadding: CGFloat = 16
    static let topMenuButtonSize: CGFloat = 52
    static let topMenuButtonSpacing: CGFloat = 12
    static let topMenuTopPadding: CGFloat = 12
    static let scrollHintBottomPadding: CGFloat = 24
    static let scrollHintHorizontalPadding: CGFloat = 18
    static let scrollHintHeight: CGFloat = 44
    static let scrollHintIconTravel: CGFloat = 5
    static let scrollHintNudgeDistance: CGFloat = 72
    static let guideOverlayOpacity: Double = 0.70
    static let guideBookWidth: CGFloat = 336
    static let guideBookHeight: CGFloat = 528
    static let guideBookCornerRadius: CGFloat = 35
    static let guideBookTitleSize: CGFloat = 24
    static let guideBookCloseIconSize: CGFloat = 20

    // OSOHomeWorldView 배경에서 벽과 바닥의 경계는 약 48% 지점이다.
    // 양파카의 몸 중심을 이 범위 안에 두면 발이 항상 바닥에 닿는다.
    static let walkableFloorCenterYRange: ClosedRange<CGFloat> = 0.52...0.72
}
