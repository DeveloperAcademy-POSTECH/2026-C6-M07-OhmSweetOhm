import Foundation

/// A selected wish follows the attachment session, independently of the first-meeting tutorial.
nonisolated struct AttachedWishProgress {
    enum Kind: String, CaseIterable {
        case greeting, wink, hand, goodNews

        var instruction: String {
            switch self {
            case .greeting: "양파카에게 인사해보세요"
            case .wink: "'윙크'라고 말해보세요"
            case .hand: "양파카에게 '손'이라고 해보세요"
            case .goodNews: "양파카에게 좋았던 일을 얘기해주세요"
            }
        }
    }
    enum Step: Equatable { case listening, achieved, celebration, singing, detach }
    let kind: Kind
    private(set) var step: Step = .listening

    init?(wishID: String?) {
        guard let wishID, let kind = Kind(rawValue: wishID) else { return nil }
        self.kind = kind
    }

    var message: String {
        switch step {
        case .listening: kind.instruction
        case .achieved: "위시리스트를 달성했어요"
        case .celebration: "우왓! 위시리스트를 달성했다!"
        case .singing: "내가 노래불러줘야지!"
        case .detach: "아이폰을 탈착해보세요"
        }
    }

    static let songResource = "YangpacaWishSong"
    var protectsCelebrationAudio: Bool { step != .listening }

    var usesSubtitle: Bool { step == .celebration || step == .singing }

    @discardableResult
    mutating func receiveSpeech(_ text: String, isFinal: Bool) -> Bool {
        guard step == .listening, isFinal else { return false }
        let matches: Bool
        switch kind {
        case .greeting: matches = SpeechPhrasePolicy.isImmediateGreeting(text)
        case .wink: matches = SpeechPhrasePolicy.isWinkRequest(text)
        case .hand: matches = SpeechPhrasePolicy.isOfferhandRequest(text)
        case .goodNews: matches = text.contains(where: { $0.isLetter || $0.isNumber })
        }
        guard matches else { return false }
        step = .achieved
        return true
    }

    mutating func finishSongPlayback(completed: Bool) {
        guard step == .singing, completed else { return }
        step = .detach
    }

    mutating func finishCelebration() {
        switch step {
        case .achieved: step = .celebration
        case .celebration: step = .singing
        default: break
        }
    }
}
