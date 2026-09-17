import Foundation
import SwiftData

@Model
final class PetRelationshipState {
    @Attribute(.unique) var id: UUID

    var intimacyXP: Int
    var intimacyLevel: Int

    var buttPatLevel: Int
    var cuteTrickLevel: Int

    var totalWalkCount: Int
    var totalWalkDuration: TimeInterval

    var buttPatCount: Int
    var cuteTrickCount: Int

    var lastTrainingDate: Date?
    var lastButtPatRewardDate: Date?
    var lastCuteTrickRewardDate: Date?
    var lastPresentedUnlockLevel: Int

    init(
        id: UUID = UUID(),
        intimacyXP: Int = 0,
        intimacyLevel: Int = 1,
        buttPatLevel: Int = 1,
        cuteTrickLevel: Int = 1,
        totalWalkCount: Int = 0,
        totalWalkDuration: TimeInterval = 0,
        buttPatCount: Int = 0,
        cuteTrickCount: Int = 0,
        lastTrainingDate: Date? = nil,
        lastButtPatRewardDate: Date? = nil,
        lastCuteTrickRewardDate: Date? = nil,
        lastPresentedUnlockLevel: Int = 1
    ) {
        self.id = id
        self.intimacyXP = intimacyXP
        self.intimacyLevel = intimacyLevel
        self.buttPatLevel = buttPatLevel
        self.cuteTrickLevel = cuteTrickLevel
        self.totalWalkCount = totalWalkCount
        self.totalWalkDuration = totalWalkDuration
        self.buttPatCount = buttPatCount
        self.cuteTrickCount = cuteTrickCount
        self.lastTrainingDate = lastTrainingDate
        self.lastButtPatRewardDate = lastButtPatRewardDate
        self.lastCuteTrickRewardDate = lastCuteTrickRewardDate
        self.lastPresentedUnlockLevel = lastPresentedUnlockLevel
    }
}
