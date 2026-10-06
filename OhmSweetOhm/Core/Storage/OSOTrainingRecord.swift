import Foundation
import SwiftData

enum OSOTrainingType: String, Sendable {
    case extendHand
}

@Model
final class OSOTrainingRecord {
    var id: UUID
    var trainingType: String
    var completedAt: Date

    init(
        id: UUID = UUID(),
        trainingType: OSOTrainingType,
        completedAt: Date = .now
    ) {
        self.id = id
        self.trainingType = trainingType.rawValue
        self.completedAt = completedAt
    }
}
