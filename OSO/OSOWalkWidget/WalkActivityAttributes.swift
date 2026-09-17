import ActivityKit
import Foundation

struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let isWalking: Bool
    }

    let petName: String
    let startDate: Date
}
