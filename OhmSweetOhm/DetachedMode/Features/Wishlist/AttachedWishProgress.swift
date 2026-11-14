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
    enum Step: Equatable { case listening, achieved, celebration, openingPerformance, singing, detach }
    let kind: Kind
    let isPerformanceReplay: Bool
    private(set) var step: Step = .listening
    private(set) var greetingCompletedSteps: Int
    private var lastUtteranceID: UInt64?

    init?(wishID: String?, greetingCompletedSteps: Int = 0, replaysPerformance: Bool = false) {
        guard let wishID, let kind = Kind(rawValue: wishID) else { return nil }
        guard !replaysPerformance || (kind == .greeting && greetingCompletedSteps >= 3) else { return nil }
        self.kind = kind
        self.isPerformanceReplay = replaysPerformance
        self.greetingCompletedSteps = min(3, max(0, greetingCompletedSteps))
        if replaysPerformance { step = .openingPerformance }
        else if kind == .greeting && self.greetingCompletedSteps == 3 { step = .achieved }
    }

    var awaitsPhoto: Bool { kind == .greeting && step == .listening && greetingCompletedSteps == 1 }
    var awaitsNameCall: Bool { kind == .greeting && step == .listening && greetingCompletedSteps == 2 }
    var guideID: String { "\(kind.rawValue)-\(step)-\(greetingCompletedSteps)" }
    static let guideDuration: TimeInterval = 5
    var celebrationDelay: TimeInterval {
        kind == .greeting && step == .achieved ? Self.guideDuration : 2
    }

    var message: String {
        switch step {
        case .listening:
            if kind == .greeting {
                switch greetingCompletedSteps {
                case 1: "양파카와 함께 사진을 찍어보세요"
                case 2: "양파카의 이름을 불러주세요"
                default: "양파카와 눈을 마주보고 인사해보세요"
                }
            } else { kind.instruction }
        case .openingPerformance: ""
        case .achieved: "위시리스트를 달성했어요"
        case .celebration: "우왓! 위시리스트를 달성했다!"
        case .singing: kind == .greeting ? "내가 노래 불러줘야지" : "내가 노래불러줘야지!"
        case .detach: kind == .greeting ? "iPhone을 탈착해 확인해보세요" : "아이폰을 탈착해보세요"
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
        if awaitsNameCall,
           PetNameRule.isCall(text, name: petName) {
            return receiveNameCall(utteranceID: utteranceID)
        }
        lastUtteranceID = utteranceID
        if kind == .greeting {
            switch greetingCompletedSteps {
            case 0 where faceDetected && SpeechPhrasePolicy.isImmediateGreeting(text): greetingCompletedSteps = 1
            default: break
            }
            return false // Greeting starts the photo step; speech cannot replace a photo.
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

    /// Consumes an already-validated name event, independently of speech finalization.
    @discardableResult
    mutating func receiveNameCall(utteranceID: UInt64? = nil) -> Bool {
        guard awaitsNameCall,
              utteranceID == nil || utteranceID != lastUtteranceID else { return false }
        lastUtteranceID = utteranceID
        greetingCompletedSteps = 3
        step = .achieved
        return true
    }

    /// Only a successful camera capture completes the second milestone.
    @discardableResult
    mutating func receivePhotoCaptured() -> Bool {
        guard awaitsPhoto else { return false }
        greetingCompletedSteps = 2
        return true
    }

    mutating func finishPerformanceOpening() {
        guard isPerformanceReplay, step == .openingPerformance else { return }
        step = .singing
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
