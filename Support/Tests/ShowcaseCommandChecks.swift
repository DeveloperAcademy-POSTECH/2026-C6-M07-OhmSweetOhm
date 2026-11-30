import Foundation

@main
struct ShowcaseCommandChecks {
    static func main() throws {
        let expected: [ShowcaseButton: [UInt8]] = [
            .idle: [1, 1, 0], .greeting: [1, 1, 1],
            .expectation: [1, 1, 2], .happy: [1, 1, 2],
            .questioned: [1, 1, 4], .surprised: [1, 1, 3],
            .disappointed: [1, 1, 5], .angry: [1, 1, 6],
            .dizzy: [1, 2, 11], .offerHand: [1, 2, 10],
            .nod: [1, 2, 12], .dance: [1, 2, 13], .walk: [1, 2, 14]
        ]
        assert(ShowcaseButton.allCases.count == 18)
        assert(ShowcaseButton.cancel.expression == nil)
        assert(ShowcaseButton.pairingTest.expression == nil)
        assert(ShowcaseButton.carrot.expression == nil)
        assert(ShowcaseButton.eatingSound.expression == nil)
        assert(ShowcaseButton.takePhoto.expression == nil)
        let photo = ShowcaseCommand(button: .takePhoto)
        let decodedPhoto = try JSONDecoder().decode(ShowcaseCommand.self, from: JSONEncoder().encode(photo))
        assert(decodedPhoto.button == .takePhoto)
        for button in ShowcaseButton.allCases where button.expression != nil {
            let expression = button.expression!
            assert(BinaryProtocolV1.encodeExpression(expression) == Data(expected[button]!))
            assert(![Emotion.closedUp, .closedDownFast, .closedDownSlow].contains(expression.eyeEmotion)
                   || button == .nod, "Only the existing Nod choreography can close the eyes")
        }
        assert(ShowcaseButton.offerHand.expression == .action(.offerHand))
        assert(ShowcaseButton.dance.expression == .action(.dance))
        assert(CharacterAction.dance.rawValue == 13)
        assert(ShowcaseButton.dance.expression != ShowcaseButton.happy.expression)
        assert(CharacterAction.dance.eyeEmotion == .happy)
        let walk = ShowcaseCommand(button: .walk)
        let decodedWalk = try JSONDecoder().decode(ShowcaseCommand.self, from: JSONEncoder().encode(walk))
        assert(decodedWalk.button == .walk)
        assert(decodedWalk.button.expression == .action(.walk))
        assert(decodedWalk.button.expression!.eyeEmotion == .idle)
        assert(CharacterAction.walk.rawValue == 14)
        assert(BinaryProtocolV1.encodeExpression(decodedWalk.button.expression!) == Data([1, 2, 14]),
               "Idle eyes must not turn Walk into an Idle body command")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var gate = ShowcaseCommandGate()
        let first = ShowcaseCommand(button: .offerHand, createdAt: now)
        let roundTrip = try JSONDecoder().decode(ShowcaseCommand.self, from: JSONEncoder().encode(first))
        assert(roundTrip.id == first.id && roundTrip.button == .offerHand)
        assert(gate.accept(roundTrip, now: now))
        assert(!gate.accept(roundTrip, now: now), "Replayed message must not move the body again")
        assert(gate.accept(ShowcaseCommand(button: .offerHand, createdAt: now), now: now),
               "A fresh tap may replay the same action")
        assert(!gate.accept(ShowcaseCommand(button: .dance, createdAt: now.addingTimeInterval(-6)), now: now))
        assert(!gate.accept(ShowcaseCommand(button: .dance, createdAt: now.addingTimeInterval(3)), now: now))
        assert(!gate.accept(ShowcaseCommand(button: .dance, createdAt: now, version: 2), now: now))
        let invalid = Data("{\"version\":1,\"id\":\"\(UUID())\",\"createdAt\":0,\"button\":\"closedUp\"}".utf8)
        assert((try? JSONDecoder().decode(ShowcaseCommand.self, from: invalid)) == nil)
        for enabled in [true, false] {
            let mode = InteractionModeCommand(enabled: enabled, createdAt: now)
            let decoded = try JSONDecoder().decode(InteractionModeCommand.self, from: JSONEncoder().encode(mode))
            assert(decoded.enabled == enabled && decoded.kind == "interactionMode")
            assert(gate.accept(decoded, now: now))
            assert(!gate.accept(decoded, now: now))
        }
        let query = InteractionModeCommand(createdAt: now)
        let decodedQuery = try JSONDecoder().decode(InteractionModeCommand.self, from: JSONEncoder().encode(query))
        assert(decodedQuery.enabled == nil && gate.accept(decodedQuery, now: now))
        assert(!gate.accept(InteractionModeCommand(enabled: true, createdAt: now.addingTimeInterval(-6)), now: now))
        let modeReply = ShowcaseReply(id: query.id, accepted: true, message: "ok", interactionModeEnabled: false)
        let decodedReply = try JSONDecoder().decode(ShowcaseReply.self, from: JSONEncoder().encode(modeReply))
        assert(decodedReply.interactionModeEnabled == false)
        print("Showcase checks passed: 13 button packets, Walk 14 with idle eyes, round trip, replay, expiry, invalid inputs")
    }
}
