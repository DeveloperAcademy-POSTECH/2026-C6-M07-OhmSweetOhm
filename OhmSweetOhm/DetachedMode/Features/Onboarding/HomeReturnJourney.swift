import Foundation

/// Return animation and first-memory guidance end at the cabinet.
nonisolated struct HomeReturnJourney {
    enum Step: Equatable { case inactive, poof, orb, memory, cabinet, collection, finished }
    private(set) var step: Step = .inactive

    init(startingOnEntry: Bool = false) {
        if startingOnEntry { step = .poof }
    }

    var isActive: Bool { step != .inactive && step != .finished }

    mutating func finish() { step = .finished }
    mutating func begin() { step = .poof }
    mutating func animationFinished(hasMemoryGuide: Bool) {
        guard step == .poof else { return }
        step = hasMemoryGuide ? .orb : .finished
    }
    mutating func openedMemory() { if step == .orb { step = .memory } }
    mutating func closedMemory() { if step == .memory { step = .cabinet } }
    mutating func openedCabinet() { if step == .cabinet { step = .collection } }
    mutating func closedCabinet() { if step == .collection { step = .finished } }
}
