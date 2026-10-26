import Foundation

/// Presentation time only. A visit neither changes crops nor consumes food.
nonisolated struct OSOHouseVisit {
    enum Phase: Equatable { case approach, openingToEnter, entering, closingInside, resting, openingToExit, exiting, closingOutside, returning }
    struct Sample {
        let phase: Phase
        let progress: Double
        let doorOpen: Double
        var walking: Bool { [.approach, .entering, .exiting, .returning].contains(phase) }
        var inside: Bool { phase == .closingInside || phase == .resting || phase == .openingToExit }
    }
    // House-local units. The waiting point clears the entire swept door plus the animal.
    static let outsideDistance: Float = 1.15
    static let insideDistance: Float = -0.9
    static let doorAngle: Float = 1.70
    static let duration: TimeInterval = 20
    let originX: Double
    let originY: Double
    var elapsed: TimeInterval = 0
    var isFinished: Bool { elapsed >= Self.duration }
    func sample(at time: TimeInterval) -> Sample {
        let t = min(Self.duration, max(0, time))
        let phase: Phase
        let start: Double
        let length: Double
        switch t {
        case ..<3: (phase, start, length) = (.approach, 0, 3)
        case ..<4: (phase, start, length) = (.openingToEnter, 3, 1)
        case ..<7: (phase, start, length) = (.entering, 4, 3)
        case ..<8: (phase, start, length) = (.closingInside, 7, 1)
        case ..<12: (phase, start, length) = (.resting, 8, 4)
        case ..<13: (phase, start, length) = (.openingToExit, 12, 1)
        case ..<16: (phase, start, length) = (.exiting, 13, 3)
        case ..<17: (phase, start, length) = (.closingOutside, 16, 1)
        default: (phase, start, length) = (.returning, 17, 3)
        }
        let p = min(1, max(0, (t - start) / length))
        let smooth = p * p * (3 - 2 * p)
        let open: Double = switch phase {
        case .openingToEnter, .openingToExit: smooth
        case .entering, .exiting: 1
        case .closingInside, .closingOutside: 1 - smooth
        default: 0
        }
        return Sample(phase: phase, progress: smooth, doorOpen: open)
    }
}
