import Foundation

@main struct HomeReturnJourneyChecks {
    static func main() {
        var journey = HomeReturnJourney(startingOnEntry: true)
        precondition(journey.step == .poof)
        journey.closedCabinet()
        precondition(journey.step == .poof, "Unrelated dismissals cannot skip the return animation")
        journey.animationFinished(hasMemoryGuide: true)
        precondition(journey.step == .orb)
        journey.openedCabinet()
        precondition(journey.step == .orb, "The cabinet cannot skip the memory step")
        journey.openedMemory()
        precondition(journey.step == .memory)
        journey.closedMemory()
        precondition(journey.step == .cabinet)
        journey.openedCabinet()
        precondition(journey.step == .collection)
        journey.closedCabinet()
        precondition(!journey.isActive, "Closing the cabinet ends guidance without a wishlist invitation")
        journey.animationFinished(hasMemoryGuide: true)
        precondition(!journey.isActive, "A late animation callback cannot restart guidance")
        for _ in 0..<5 {
            journey.begin()
            precondition(journey.step == .poof)
            journey.animationFinished(hasMemoryGuide: false)
            precondition(journey.step == .finished, "Regular returns go directly to the diary without dialogue bubbles")
        }
        journey.begin()
        journey.finish()
        precondition(!journey.isActive)
        print("PASS: return animation, memory and cabinet guidance, diary-only return, repeated visits and late callbacks")
    }
}
