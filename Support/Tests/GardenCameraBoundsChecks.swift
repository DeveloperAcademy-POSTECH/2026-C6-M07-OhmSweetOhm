@main struct GardenCameraBoundsChecks {
    static func main() {
        // Every supported zoom and a range of viewport aspect ratios keep the
        // island's center visible even after an extreme repeated drag.
        for halfWidth: Float in [0.8, 1.42, 1.78, 2.37, 3.55, 4.18, 8] {
            let right = GardenCameraBounds.clamp(10_000, viewportHalfWidth: halfWidth)
            let left = GardenCameraBounds.clamp(-10_000, viewportHalfWidth: halfWidth)
            precondition(right <= halfWidth * 0.75 && left >= -halfWidth * 0.75)
            precondition(right == -left)
            precondition(GardenCameraBounds.clamp(right, viewportHalfWidth: halfWidth) == right)
        }
        let zoomedOffset = GardenCameraBounds.clamp(10_000, viewportHalfWidth: 1.42)
        let zoomedOutOffset = GardenCameraBounds.clamp(zoomedOffset, viewportHalfWidth: 3.55)
        precondition(zoomedOutOffset < zoomedOffset && zoomedOutOffset <= 0.2)
        precondition(GardenCameraBounds.clamp(.nan, viewportHalfWidth: 3) == 0)
        precondition(GardenCameraBounds.clamp(1, viewportHalfWidth: 0) == 0)
        print("PASS: extreme pans retain the island center and zoom-out tightens bounds")
    }
}
