import Foundation

nonisolated enum FeedingMemoryContent {
    static func artwork(for emotion: Emotion) -> String {
        switch emotion {
        case .happy: "YangpacaHappy"
        case .expectation: "YangpacaExpectation"
        case .angry: "YangpacaAngry"
        case .disappointed: "YangpacaDisappointed"
        case .surprised: "YangpacaSurprised"
        case .questioned: "YangpacaQuestioned"
        case .idle, .greeting: "YangpacaGreeting"
        case .closedDownSlow: "YangpacaSad"
        case .closedUp, .closedDownFast, .dizzy: "YangpacaExhausted"
        }
    }

    static func text(for seed: Seed) -> String {
        for text in [seed.utterance, seed.evidence] {
            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return text }
        }
        switch seed.source {
        case .offerHand: return "손을 내밀며 함께 교감했어요"
        case .wink: return "윙크로 마음을 전했어요"
        case .fist: return "주먹 동작으로 함께 교감했어요"
        case .nameCall: return "이름을 불러줬어요"
        case .story: return "함께 이야기를 나눴어요"
        }
    }
}
