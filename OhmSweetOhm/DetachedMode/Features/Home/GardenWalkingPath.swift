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
        Navigator(obstacles: obstacles).routeToBed(from: start, bed: bed)
    }

    static func route(from start: SIMD2<Float>, to destination: SIMD2<Float>, obstacles: [Obstacle]) -> [SIMD2<Float>]? {
        Navigator(obstacles: obstacles).route(from: start, to: destination)
    }

    /// The island and bed footprints do not move. Build occupancy once per scene,
    /// and share one shortest-path tree across all watering approach candidates.
    struct Navigator {
        private let walkable: Set<Cell>

        init(obstacles: [Obstacle]) {
            var cells: Set<Cell> = []
            for x in -20...20 {
                for y in -20...20 {
                    let cell = Cell(x: x, y: y)
                    if GardenWalkingPath.isWalkable(Self.point(cell), obstacles: obstacles) { cells.insert(cell) }
                }
            }
            walkable = cells
        }

        private static func cell(_ p: SIMD2<Float>) -> Cell {
            Cell(x: Int((p.x / step).rounded()), y: Int((p.y / step).rounded()))
        }

        private static func point(_ c: Cell) -> SIMD2<Float> { SIMD2(Float(c.x) * step, Float(c.y) * step) }

        private func search(from source: Cell, stoppingAt target: Cell? = nil) -> (parents: [Cell: Cell], distances: [Cell: Int]) {
            guard walkable.contains(source) else { return ([:], [:]) }
            var queue = [source]
            var distances = [source: 0]
            var parents: [Cell: Cell] = [:]
            var cursor = 0
            while cursor < queue.count {
                let current = queue[cursor]
                cursor += 1
                if current == target { break }
                for delta in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let next = Cell(x: current.x + delta.0, y: current.y + delta.1)
                    if distances[next] == nil, walkable.contains(next) {
                        distances[next] = (distances[current] ?? 0) + 1
                        parents[next] = current
                        queue.append(next)
                    }
                }
            }
            return (parents, distances)
        }

        private static func path(to target: Cell, parents: [Cell: Cell]) -> [SIMD2<Float>] {
            var cells = [target]
            var next = target
            while let parent = parents[next] { cells.append(parent); next = parent }
            var simplified: [SIMD2<Float>] = []
            for p in cells.reversed().map(point) {
                if simplified.count >= 2 {
                    let a = simplified[simplified.count - 2]
                    let b = simplified[simplified.count - 1]
                    if (a.x == b.x && b.x == p.x) || (a.y == b.y && b.y == p.y) { simplified.removeLast() }
                }
                simplified.append(p)
            }
            return simplified
        }

        func routeToBed(from start: SIMD2<Float>, bed: SIMD2<Float>) -> [SIMD2<Float>]? {
            let tree = search(from: Self.cell(start))
            // Dense outer beds are watered from the nearest accessible lane.
            for radius: Float in [0.66, 0.94, 1.22, 1.5, 1.65] {
                let candidates = (0..<8).map { direction in
                    let angle = Float(direction) * .pi / 4
                    return bed + SIMD2(cos(angle), sin(angle)) * radius
                }
                var best: (target: Cell, distance: Int)?
                for target in candidates.map(Self.cell) {
                    if let distance = tree.distances[target], distance < (best?.distance ?? .max) {
                        best = (target, distance)
                    }
                }
                if let best { return Self.path(to: best.target, parents: tree.parents) }
            }
            return nil
        }

        func route(from start: SIMD2<Float>, to destination: SIMD2<Float>) -> [SIMD2<Float>]? {
            let target = Self.cell(destination)
            guard walkable.contains(target) else { return nil }
            let tree = search(from: Self.cell(start), stoppingAt: target)
            guard tree.distances[target] != nil else { return nil }
            return Self.path(to: target, parents: tree.parents)
        }
    }
}
