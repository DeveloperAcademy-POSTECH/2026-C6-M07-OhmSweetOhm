import Foundation

/// Presentation-only activity. Crop quantities and growth deadlines stay in the Store.
nonisolated struct OSOFarmLife {
    struct Sample {
        var x: Double
        var y: Double
        var walking: Bool
        var direction: Double
        var laneDirection: Double
        var watering: Bool
        var stretching: Double
        var plotIndex: Int
        var emoji: String?
    }

    static func plotPosition(_ index: Int, lowerRowY: Double = 0.66) -> (x: Double, y: Double) {
        (0.18 + Double(index % 3) * 0.31, lowerRowY - (index < 3 ? 0.065 : 0))
    }

    /// Feet are behind the tended row: two lanes, one behind each row of plots.
    static func walkingGroundY(_ index: Int, lowerRowY: Double = 0.66) -> Double {
        plotPosition(index, lowerRowY: lowerRowY).y - 0.03
    }
    static func plotDepthY(_ index: Int, lowerRowY: Double = 0.66) -> Double {
        plotPosition(index, lowerRowY: lowerRowY).y + 0.01
    }

    struct Point: Equatable { var x: Double; var y: Double }
    struct Travel {
        let point: Point
        let dx: Double
        let dy: Double
        var laneDirection: Double { abs(dx) < 0.000001 && abs(dy) > 0.000001 ? (dy > 0 ? 1 : -1) : 0 }
    }
    static let aisles = [0.335, 0.645]

    /// Coordinates refer to feet. Cross the planted row only at an inter-column aisle.
    static func route(from: Point, to: Point, lowerRowY: Double) -> [Point] {
        let rear = walkingGroundY(0, lowerRowY: lowerRowY)
        let middle = walkingGroundY(3, lowerRowY: lowerRowY)
        if max(from.y, to.y) <= rear + 0.000001 || min(from.y, to.y) >= middle - 0.000001 {
            return [from, to]
        }
        let aisle = aisles.min { a, b in
            let costA = abs(from.x-a) + abs(to.x-a)
            let costB = abs(from.x-b) + abs(to.x-b)
            return abs(costA-costB) < 0.000001 ? abs(from.x-a) < abs(from.x-b) : costA < costB
        }!
        let points = [from, Point(x: aisle, y: from.y), Point(x: aisle, y: to.y), to]
        return points.enumerated().compactMap { index, point in
            index == 0 || point != points[index-1] ? point : nil
        }
    }

    static func travel(from: Point, to: Point, progress: Double, lowerRowY: Double) -> Travel {
        let points = route(from: from, to: to, lowerRowY: lowerRowY)
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x-$0.x, ($1.y-$0.y) * 2) }
        let total = lengths.reduce(0, +)
        guard total > 0.000001 else { return Travel(point: to, dx: 0, dy: 0) }
        var remaining = min(1, max(0, progress)) * total
        for index in lengths.indices {
            let length = lengths[index]
            if remaining <= length || index == lengths.count - 1 {
                let a = points[index], b = points[index+1]
                let t = length > 0 ? min(1, remaining / length) : 1
                return Travel(point: Point(x: a.x+(b.x-a.x)*t, y: a.y+(b.y-a.y)*t), dx: b.x-a.x, dy: b.y-a.y)
            }
            remaining -= length
        }
        return Travel(point: to, dx: 0, dy: 0)
    }

    static func sample(elapsed: TimeInterval, farm: OSOFarmState, hungry: Bool, lowerRowY: Double = 0.66) -> Sample {
        let elapsed = max(0, elapsed)
        let index = Int(elapsed / 12) % OSOCareRules.plotCount
        let phase = elapsed.truncatingRemainder(dividingBy: 12)
        let previousIndex = (index + OSOCareRules.plotCount - 1) % OSOCareRules.plotCount
        let previous = plotPosition(previousIndex, lowerRowY: lowerRowY)
        let previousFeet = walkingGroundY(previousIndex, lowerRowY: lowerRowY)
        let targetFeet = walkingGroundY(index, lowerRowY: lowerRowY)
        let target = plotPosition(index, lowerRowY: lowerRowY)
        let progress = min(1, phase / 4)
        let blend = progress * progress * (3 - 2 * progress)
        let motion = travel(from: Point(x: previous.x, y: previousFeet),
                            to: Point(x: target.x, y: targetFeet), progress: blend, lowerRowY: lowerRowY)
        let watering = phase >= 4 && phase < 8 && farm.phase == .growing && farm.containsCrop(at: index)
        let stretch = phase >= 8 ? pow(sin((phase - 8) / 4 * .pi), 2) : 0
        let emoji: String?
        if watering && phase < 5.5 {
            emoji = "💧🌱"
        } else if hungry && elapsed.truncatingRemainder(dividingBy: 36) < 2.5 {
            emoji = "🍽️"
        } else {
            emoji = nil
        }
        return Sample(
            x: motion.point.x, y: motion.point.y - 0.06,
            walking: phase < 4, direction: motion.dx >= 0 ? 1 : -1, laneDirection: phase < 4 ? motion.laneDirection : 0,
            watering: watering, stretching: stretch, plotIndex: index, emoji: emoji)
    }
}
