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
    private(set) var greetingCompletedSteps: Int
    private var lastUtteranceID: UInt64?

    init?(wishID: String?, greetingCompletedSteps: Int = 0) {
        guard let wishID, let kind = Kind(rawValue: wishID) else { return nil }
        self.kind = kind
        self.greetingCompletedSteps = min(3, max(0, greetingCompletedSteps))
        if kind == .greeting && self.greetingCompletedSteps == 3 { step = .achieved }
    }

    var awaitsCarrot: Bool { kind == .greeting && step == .listening && greetingCompletedSteps == 2 }

    var message: String {
        switch step {
        case .listening:
            if kind == .greeting {
                switch greetingCompletedSteps {
                case 1: "양파카의 이름을 불러주세요"
                case 2: "양파카에게 당근을 먹여주세요"
                default: "양파카와 눈을 마주보고 인사해보세요"
                }
            } else { kind.instruction }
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
    mutating func receiveSpeech(_ text: String, isFinal: Bool, faceDetected: Bool = false,
                               petName: String = AppPreferences.defaultPetName, utteranceID: UInt64? = nil) -> Bool {
        guard step == .listening, isFinal else { return false }
        guard utteranceID == nil || utteranceID != lastUtteranceID else { return false }
        lastUtteranceID = utteranceID
        if kind == .greeting {
            switch greetingCompletedSteps {
            case 0 where faceDetected && SpeechPhrasePolicy.isImmediateGreeting(text): greetingCompletedSteps = 1
            case 1 where PetNameRule.isCall(text, name: petName): greetingCompletedSteps = 2
            default: break
            }
            return false // The final milestone is a hardware feeding event.
        }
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

    @discardableResult
    mutating func receiveCarrot() -> Bool {
        guard awaitsCarrot else { return false }
        greetingCompletedSteps = 3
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
