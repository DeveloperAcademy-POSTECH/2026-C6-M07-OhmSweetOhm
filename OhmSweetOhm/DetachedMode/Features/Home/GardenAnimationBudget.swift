import Foundation

/// Bounds CPU pose/transform commits, not RealityKit's renderer frame rate.
struct GardenAnimationBudget {
    private var accumulated: Float = 0

    mutating func reset() { accumulated = 0 }

    mutating func consume(delta: Float, thermal: ProcessInfo.ThermalState,
                          lowPower: Bool) -> Float? {
        guard delta.isFinite, delta > 0 else { return nil }
        guard thermal != .critical else { reset(); return nil }
        let rate: Float = lowPower || thermal == .serious ? 15 : 30
        accumulated += min(delta, 0.1)
        guard accumulated + 0.00001 >= 1 / rate else { return nil }
        let step = accumulated
        accumulated = 0
        return step
    }
}
