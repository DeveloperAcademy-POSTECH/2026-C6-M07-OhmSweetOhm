import Foundation

@main struct GardenWalkingPathChecks {
    static func main() {
        let obstacles = [GardenWalkingPath.Obstacle(center: [0, 0], halfSize: [0.35, 0.7])]
        let route = GardenWalkingPath.route(from: [-1.5, 0], to: [1.5, 0], obstacles: obstacles)!
        precondition(route.count > 2, "The route must go around the planted bed")
        for (a, b) in zip(route, route.dropFirst()) {
            precondition(a.x == b.x || a.y == b.y, "No diagonal corner cutting")
            for i in 0...100 {
                let point = a + (b - a) * Float(i) / 100
                precondition(GardenWalkingPath.isWalkable(point, obstacles: obstacles), "Walking segments must stay outside inflated beds")
            }
        }
        precondition(GardenWalkingPath.route(from: [0, 0], to: [1, 1], obstacles: obstacles) == nil)
        precondition(GardenWalkingPath.route(from: [-1, 1], to: [4, 4], obstacles: []) == nil)
        let wall = [GardenWalkingPath.Obstacle(center: [0, 0], halfSize: [0.2, 3])]
        precondition(GardenWalkingPath.route(from: [-1, 0], to: [1, 0], obstacles: wall) == nil)
        let crowdedBed = SIMD2<Float>(0, 0)
        precondition(GardenWalkingPath.routeToBed(from: [-1.5, 0], bed: crowdedBed, obstacles: obstacles) != nil,
                     "A planted bed must be tended from an accessible position outside its bounds")
        print("PASS: garden routes avoid beds, stay on the island and reject unreachable destinations")
    }
}
