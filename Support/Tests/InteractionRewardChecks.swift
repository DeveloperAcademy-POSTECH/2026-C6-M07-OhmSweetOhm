import Foundation

@main struct InteractionRewardChecks {
    static func seed(_ snack: SnackKind, consumed: Bool = false) -> Seed {
        Seed(id: UUID(), eventID: UUID().uuidString, evidence: "기억", emotion: .happy,
             occurredAt: .now, source: .story, snack: snack, consumedAt: consumed ? .now : nil)
    }
    static func main() {
        let old = seed(.hay)
        let previouslyEaten = seed(.carrot, consumed: true)
        let snapshot = InteractionSessionSnapshot(seeds: [old, previouslyEaten])
        let carrot1 = seed(.carrot)
        let carrot2 = seed(.carrot)
        let onion = seed(.onion)
        let result = snapshot.summary(current: [old, previouslyEaten, carrot1, carrot2, onion])
        precondition(result.earned.count == 3 && result.eaten.isEmpty)
        precondition(result.count(of: .carrot) == 2 && result.count(of: .onion) == 1 && result.count(of: .hay) == 0)
        var eatenNow = old
        eatenNow.consumedAt = .now
        let consumedResult = snapshot.summary(current: [eatenNow, previouslyEaten, carrot1])
        precondition(consumedResult.earned.count == 1 && consumedResult.eaten.map(\.id) == [old.id])
        precondition(consumedResult.count(of: .hay) == 1 && consumedResult.count(of: .carrot) == 0)
        let empty = snapshot.summary(current: [old, previouslyEaten])
        precondition(empty.earned.isEmpty && empty.eaten.isEmpty)
        // Reopening the summary never awards or consumes another record.
        precondition(snapshot.summary(current: [old, previouslyEaten, carrot1, carrot2, onion]).earned.map(\.id) == result.earned.map(\.id))
        print("PASS: session rewards exclude history, preserve repeated interactions and count actual new consumption")
    }
}
