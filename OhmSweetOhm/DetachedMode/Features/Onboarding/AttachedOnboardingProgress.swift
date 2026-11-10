import Foundation

/// Only committed utterances advance the tutorial; recognition previews may still change.
nonisolated struct AttachedOnboardingProgress {
    enum Step: Equatable {
        case waking, memory, greeting, callName, carrot, eating, prank, prankReaction, finished
    }

    private(set) var step: Step = .waking

    var message: String? {
        switch step {
        case .waking: nil
        case .memory: "양파카가 이 순간을 기억하고 싶어해요"
        case .greeting: "양파카에게 안녕이라고 인사해보세요"
        case .callName: "양파카라고 불러보세요"
        case .carrot: "당근을 화면 아래에 가져다대면 먹을 수 있어요"
        case .eating: "너무 맛있다"
        case .prank: "양파카한테 장난 한번 쳐볼까요?"
        case .prankReaction: nil
        case .finished: "아이폰을 탈착해볼까요?"
        }
    }

    mutating func finishPresentation() {
        if step == .waking { step = .memory }
        else if step == .memory { step = .greeting }
        else if step == .eating { step = .prank }
        else if step == .prankReaction { step = .finished }
    }

    @discardableResult
    mutating func receiveCarrot() -> Bool {
        guard step == .carrot else { return false }
        step = .eating
        return true
    }

    mutating func skipCarrot() {
        guard step == .carrot else { return }
        step = .prank
    }

    mutating func receiveSpeech(_ text: String) {
        switch step {
        case .greeting:
            if GreetingRule.keywordCount(in: text) > 0 { step = .callName }
        case .callName:
            if PetNameRule.isCall(text, name: "양파카") { step = .carrot }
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
