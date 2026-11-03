import Foundation

/// Grid routing with inflated obstacles keeps the character off the planted beds.
nonisolated enum GardenWalkingPath {
    struct Obstacle {
        let center: SIMD2<Float>
        let halfSize: SIMD2<Float>
    }
    private struct Cell: Hashable { let x: Int; let y: Int }
    static let step: Float = 0.14
    static let clearance: Float = 0.24

    static func isWalkable(_ point: SIMD2<Float>, obstacles: [Obstacle]) -> Bool {
        guard point.x * point.x + point.y * point.y < 2.80 * 2.80 else { return false }
        return !obstacles.contains {
            abs(point.x - $0.center.x) < $0.halfSize.x + clearance &&
            abs(point.y - $0.center.y) < $0.halfSize.y + clearance
        }
    }

    static func routeToBed(from start: SIMD2<Float>, bed: SIMD2<Float>, obstacles: [Obstacle]) -> [SIMD2<Float>]? {
        // Dense outer beds are watered from the nearest accessible lane.
        for radius: Float in [0.66, 0.94, 1.22, 1.5, 1.65] {
            let candidates = (0..<8).map { direction in
                let angle = Float(direction) * .pi / 4
                return bed + SIMD2(cos(angle), sin(angle)) * radius
            }
            let routes = candidates.compactMap { route(from: start, to: $0, obstacles: obstacles) }
            func length(_ path: [SIMD2<Float>]) -> Float {
                zip(path, path.dropFirst()).reduce(0) {
                    let delta = $1.1 - $1.0
                    return $0 + sqrt(delta.x * delta.x + delta.y * delta.y)
                }
            }
            if let path = routes.min(by: { length($0) < length($1) }) { return path }
        }
        return nil
    }

    static func route(from start: SIMD2<Float>, to destination: SIMD2<Float>, obstacles: [Obstacle]) -> [SIMD2<Float>]? {
        func cell(_ p: SIMD2<Float>) -> Cell { Cell(x: Int((p.x / step).rounded()), y: Int((p.y / step).rounded())) }
        func point(_ c: Cell) -> SIMD2<Float> { SIMD2(Float(c.x) * step, Float(c.y) * step) }
        let source = cell(start)
        let target = cell(destination)
        guard isWalkable(point(source), obstacles: obstacles), isWalkable(point(target), obstacles: obstacles) else { return nil }
        var queue = [source]
        var visited: Set<Cell> = [source]
        var parents: [Cell: Cell] = [:]
        var cursor = 0
        while cursor < queue.count {
            let current = queue[cursor]
            cursor += 1
            if current == target {
                var cells = [current]
                var next = current
                while let parent = parents[next] { cells.append(parent); next = parent }
                let path = cells.reversed().map(point)
                // Keep only turns, so the character walks continuously along each lane.
                var simplified: [SIMD2<Float>] = []
                for p in path {
                    if simplified.count >= 2 {
                        let a = simplified[simplified.count - 2]
                        let b = simplified[simplified.count - 1]
                        if (a.x == b.x && b.x == p.x) || (a.y == b.y && b.y == p.y) { simplified.removeLast() }
                    }
                    simplified.append(p)
                }
                return simplified
            }
            for delta in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let next = Cell(x: current.x + delta.0, y: current.y + delta.1)
                if !visited.contains(next), isWalkable(point(next), obstacles: obstacles) {
                    visited.insert(next)
                    parents[next] = current
                    queue.append(next)
                }
            }
        }
        return nil
    }
}
