import Foundation

/// Progress advances only when the user performs the highlighted action.
nonisolated struct HomeReturnJourney {
    enum Step: Equatable { case inactive, poof, returned, saveMemory, diary, orb, memory, cabinet, collection, wishlist, wishGuide, attachment, finished }
    private(set) var isStep1 = false
    private(set) var step: Step = .inactive
    init(startingOnEntry: Bool = false) {
        if startingOnEntry { step = .poof }
    }

    var isActive: Bool { step != .inactive && step != .finished }

    mutating func finish() { step = .finished }
    mutating func begin() { isStep1 = false; step = .poof }
    mutating func beginStep1() { isStep1 = true; step = .poof }
    mutating func animationFinished() { if step == .poof { step = .returned } }
    mutating func nextThought(hasMemoryGuide: Bool) {
        switch step {
        case .returned: step = .saveMemory
        case .saveMemory: step = isStep1 ? .diary : (hasMemoryGuide ? .orb : .finished)
        case .diary: step = .orb
        default: break
        }
    }
    mutating func previous() {
        switch step {
        case .returned: step = .poof
        case .saveMemory: step = .returned
        case .diary: step = .saveMemory
        case .orb: step = isStep1 ? .diary : .saveMemory
        case .memory: step = .orb
        case .cabinet: step = .memory
        default: break
        }
    }
    mutating func openedMemory() { if step == .orb { step = .memory } }
    mutating func closedMemory() { if step == .memory { step = isStep1 ? .finished : .cabinet } }
    mutating func openedCabinet() { if step == .cabinet { step = .collection } }
    mutating func closedCabinet() { if step == .collection { step = .wishlist } }
    mutating func openedWish() { if step == .wishlist { step = .wishGuide } }
    mutating func closedWish() { if step == .wishGuide { step = .wishlist } }
    mutating func startedAttachment() { if step == .wishGuide { step = .attachment } }
    mutating func returnedToWish() { if step == .attachment { step = .wishGuide } }
    mutating func finishedAttachment() { if step == .attachment { step = .finished } }
}
