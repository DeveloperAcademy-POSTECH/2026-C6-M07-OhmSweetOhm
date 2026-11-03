import Foundation
import RealityKit

@main
struct BambooGroveChecks {
    @MainActor static func main() {
        let character = Entity()
        let root = Entity()
        root.addChild(character)
        let obstacles = [GardenWalkingPath.Obstacle(center: [0.7, 0.7], halfSize: [0.3, 0.3])]
        let caretaker = GardenCaretaker(character: character, groundY: 0, beds: [],
                                         obstacles: obstacles, root: root)
        var arrivals = 0
        precondition(!caretaker.walkToBambooGrove { arrivals += 1 }, "Inactive gardens cannot navigate")
        caretaker.setActive(true, reduceMotion: false)
        precondition(caretaker.walkToBambooGrove { arrivals += 1 })
        precondition(!caretaker.walkToBambooGrove { arrivals += 100 }, "Repeated taps cannot replace the trip")
        caretaker.advance(1.0 / 30)
        precondition(arrivals == 0, "Attached mode waits for actual arrival")
        for _ in 0..<900 where arrivals == 0 {
            caretaker.advance(1.0 / 30)
            let point = SIMD2(character.position.x, character.position.z)
            precondition(GardenWalkingPath.isWalkable(point, obstacles: obstacles), "Walking must avoid beds")
        }
        precondition(arrivals == 1)
        precondition(simd_distance(SIMD2(character.position.x, character.position.z),
                                   HomeGardenScene.bambooGroveEntrance) < 0.03)
        for _ in 0..<30 { caretaker.advance(1.0 / 30) }
        precondition(arrivals == 1, "Arrival fires exactly once")

        precondition(caretaker.walkToBambooGrove { arrivals += 100 })
        caretaker.setActive(false, reduceMotion: false)
        for _ in 0..<30 { caretaker.advance(1.0 / 30) }
        precondition(arrivals == 1, "Leaving the garden cancels navigation")
        caretaker.setActive(true, reduceMotion: false)
        precondition(caretaker.walkToBambooGrove { arrivals += 1 }, "A return visit accepts a new trip")
        caretaker.setActive(true, reduceMotion: true)
        precondition(!caretaker.walkToBambooGrove { arrivals += 100 })
        caretaker.setActive(true, reduceMotion: false)
        for _ in 0..<30 { caretaker.advance(1.0 / 30) }
        precondition(arrivals == 1, "Reduce Motion cancels a pending animated arrival")
        print("PASS: grove walk avoids obstacles, waits for arrival, ignores repeat taps, cancels on exit, and accepts return visits")
    }
}
