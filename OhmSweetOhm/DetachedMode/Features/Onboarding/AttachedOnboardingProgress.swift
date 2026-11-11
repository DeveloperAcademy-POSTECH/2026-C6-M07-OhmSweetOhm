import Foundation

/// Only committed utterances advance the tutorial; recognition previews may still change.
nonisolated struct AttachedOnboardingProgress {
    enum Step: Equatable {
        case waking, memory, photoNotice, photoReassurance, greeting, callName, carrot, eating, beforeMeeting, favoriteSong, dislikedFood, prank, prankReaction, finished, skipped
    }

    private(set) var step: Step = .waking
    private var lastConversationUtteranceID: UInt64?

    var message: String? {
        switch step {
        case .waking: "양파카는 말을 할 수 없어요 소리와 행동으로 표현해요"
        case .memory: "양파카가 이 순간을 기억하고 싶어해요"
        case .photoNotice: "기억하기 위해 사진을 찍을 수도 있어요"
        case .photoReassurance: "깜짝 놀라지 마세요~"
        case .greeting: "양파카에게 안녕이라고 인사해보세요"
        case .callName: "양파카라고 불러보세요"
        case .carrot: "당근을 화면 아래에 가져다대면 먹을 수 있어요"
        case .eating: "너무 맛있다"
        case .beforeMeeting: "양파카를 만나러 오기 전에 무엇을 하고 있었나요"
        case .favoriteSong: "좋아하는 노래가 있나요? 왜 좋은가요?"
        case .dislikedFood: "싫어하는 음식이 있나요? 왜 싫은지 알려주세요."
        case .prank: "양파카의 눈을 가려볼까요?"
        case .prankReaction: nil
        case .finished: "아이폰을 탈착해볼까요?"
        case .skipped: nil
        }
    }

    mutating func skip() {
        step = .skipped
    }

    mutating func finishPresentation() {
        if step == .waking { step = .memory }
        else if step == .memory { step = .photoNotice }
        else if step == .photoNotice { step = .photoReassurance }
        else if step == .photoReassurance { step = .greeting }
        else if step == .eating { step = .beforeMeeting }
        else if step == .prankReaction { step = .finished }
    }

    var remainingMemoryMessages: Int {
        switch step {
        case .memory: 3
        case .photoNotice: 2
        case .photoReassurance: 1
        default: 0
        }
    }

    @discardableResult
    mutating func receiveCarrot() -> Bool {
        guard step == .carrot else { return false }
        step = .eating
        return true
    }

    mutating func skipCarrot() {
        guard step == .carrot else { return }
        step = .beforeMeeting
    }

    mutating func receiveSpeech(_ text: String, utteranceID: UInt64? = nil) {
        switch step {
        case .greeting:
            if GreetingRule.keywordCount(in: text) > 0 { step = .callName }
        case .callName:
            if PetNameRule.isCall(text, name: "양파카") { step = .carrot }
        case .beforeMeeting, .favoriteSong, .dislikedFood:
            guard text.contains(where: { $0.isLetter || $0.isNumber }),
                  utteranceID == nil || utteranceID != lastConversationUtteranceID else { return }
            lastConversationUtteranceID = utteranceID
            switch step {
            case .beforeMeeting: step = .favoriteSong
            case .favoriteSong: step = .dislikedFood
            default: step = .prank
            }
        default: break
        }
    }

    @discardableResult
    mutating func receivePrank() -> Bool {
        guard step == .prank else { return false }
        step = .prankReaction
        return true
    }

}
