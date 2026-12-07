import Foundation

nonisolated enum SnackKind: String, Codable, CaseIterable, Sendable {
    case carrot, hay, onion

    var title: String {
        switch self {
        case .carrot: "당근"
        case .hay: "건초"
        case .onion: "양파"
        }
    }

    var assetName: String {
        switch self {
        case .carrot: "SnackCarrot"
        case .hay: "SnackHay"
        case .onion: "SnackOnion"
        }
    }
}

nonisolated enum SeedSource: String, Codable, Sendable {
    case story, offerHand, wink, fist, nameCall
}

nonisolated struct SeedEvent: Codable, Sendable {
    let eventID: String
    let evidence: String?
    let emotion: Emotion
    let occurredAt: Date
    let source: SeedSource
    var utterance: String? = nil

    var snack: SnackKind? {
        // Interaction source wins over the resulting expression (e.g. fist -> angry).
        guard source == .story else { return .carrot }
        switch emotion {
        case .happy, .expectation: return .onion
        case .disappointed, .angry: return .hay
        default: return nil
        }
    }
}

nonisolated struct Seed: Identifiable, Codable, Sendable {
    let id: UUID
    let eventID: String
    let evidence: String?
    let emotion: Emotion
    let occurredAt: Date
    let source: SeedSource
    let snack: SnackKind
    var hardwareFeedID: UUID? = nil
    var consumedAt: Date? = nil
    var utterance: String? = nil
}
