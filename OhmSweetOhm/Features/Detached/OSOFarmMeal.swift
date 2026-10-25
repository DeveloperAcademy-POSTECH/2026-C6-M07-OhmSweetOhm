import Foundation

/// Active-screen time only: travel to the trough, chew one bale, return to the farm.
nonisolated struct OSOFarmMeal {
    static let trough = (x: 0.54, y: 0.44)
    static let approachDuration: TimeInterval = 3
    static let biteTime: TimeInterval = 8
    static let duration: TimeInterval = 11
    let id = UUID()
    let originX: Double
    let originY: Double
    var lowerRowY: Double = 0.66
    var elapsed: TimeInterval = 0
    var consumed = false

    var isEating: Bool { elapsed >= Self.approachDuration && elapsed < Self.biteTime }
    var isFinished: Bool { elapsed >= Self.duration }
    var position: (x: Double, y: Double) { position(at: elapsed) }
    func position(at time: TimeInterval) -> (x: Double, y: Double) {
        let motion = travel(at: time)
        return (motion.point.x, motion.point.y - 0.06)
    }

    func travel(at time: TimeInterval) -> OSOFarmLife.Travel {
        let returning = time >= Self.biteTime
        let progress = min(1, max(0, returning ? (time - Self.biteTime) / 3 : time / 3))
        let blend = progress * progress * (3 - 2 * progress)
        let motion = OSOFarmLife.travel(from: .init(x: originX, y: originY + 0.06),
                                       to: .init(x: Self.trough.x, y: Self.trough.y + 0.06),
                                       progress: returning ? 1 - blend : blend, lowerRowY: lowerRowY)
        return .init(point: motion.point, dx: returning ? -motion.dx : motion.dx, dy: returning ? -motion.dy : motion.dy)
    }
}
