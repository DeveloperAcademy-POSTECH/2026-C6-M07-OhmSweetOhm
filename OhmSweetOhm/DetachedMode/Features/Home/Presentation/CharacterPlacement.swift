import Foundation

/// Fixed home character and orb placement, shared with the return guide hit target.
struct CharacterPlacement {
    static let homeX = 468.0, homeGroundY = 1250.0
    // Idle GIF contact circle in 640px coordinates: center (505, 437), radius 112.
    // Convert its glass center to the full 859 × 969 orb artwork's center.
    /// Main home orb size multiplier: 1.0 = current size, 1.1 = 10% larger.
    static let orbScale = 1.25
    /// Additional vertical offset in screen points; positive moves the orb down.
    /// 구슬 영역이랑 터치 영역 함께 조절
    static let orbVerticalOffset = 10.0
    /// Additional horizontal offset in screen points; positive moves the orb right.
    static let orbHorizontalOffset = 5.0
    static let orbWidth = 224 * CharacterAnimationLayout.idleStageScale * orbScale
    static let orbHeight = orbWidth * 969 / 859
    static let orbOffsetX = (505 - 320) * CharacterAnimationLayout.idleStageScale
    static let orbOffsetY = (437 - CharacterAnimationLayout.idleSourceFoot) * CharacterAnimationLayout.idleStageScale + orbWidth * 55 / 859
}
