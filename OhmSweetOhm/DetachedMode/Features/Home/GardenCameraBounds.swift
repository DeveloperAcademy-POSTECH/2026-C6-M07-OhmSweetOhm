/// Keep the island's center inside the middle 75% of the viewport width.
/// At wider framing only a small nudge is needed; zoomed framing allows exploration.
enum GardenCameraBounds {
    static func horizontalPanLimit(viewportHalfWidth: Float) -> Float {
        guard viewportHalfWidth.isFinite, viewportHalfWidth > 0 else { return 0 }
        let islandHalfWidth: Float = 3.15
        let exploration = max(0.2, islandHalfWidth - viewportHalfWidth * 0.9)
        return min(exploration, viewportHalfWidth * 0.75)
    }

    static func clamp(_ offset: Float, viewportHalfWidth: Float) -> Float {
        guard offset.isFinite else { return 0 }
        let limit = horizontalPanLimit(viewportHalfWidth: viewportHalfWidth)
        return min(limit, max(-limit, offset))
    }
}
