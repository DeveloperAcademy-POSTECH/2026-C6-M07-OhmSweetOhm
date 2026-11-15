import Foundation

/// Tutorial speech advances using live speech and silence boundaries.
nonisolated struct AttachedOnboardingProgress {
    enum Step: Equatable {
        case waking, memory, photoNotice, photoReassurance, greeting, callName, carrot, eating, beforeMeeting, favoriteSong, dislikedFood, prank, prankReaction, finished, skipped
    }

    private(set) var step: Step = .waking
    private var lastConversationUtteranceID: UInt64?

    private var beforeMeetingStartedAt: TimeInterval?
    private var beforeMeetingLastVoiceAt: TimeInterval?
    private var showedBeforeMeetingCuriosity = false

    /// Returns true once, one second after speech starts. Silence advances independently of transcription.
    mutating func updateBeforeMeeting(at time: TimeInterval, lastVoiceAt: TimeInterval?, speaking: Bool) -> Bool {
        guard step == .beforeMeeting else { return false }
        if speaking {
            if beforeMeetingStartedAt == nil { beforeMeetingStartedAt = time }
            beforeMeetingLastVoiceAt = lastVoiceAt ?? time
        } else if beforeMeetingStartedAt != nil, let lastVoiceAt {
            beforeMeetingLastVoiceAt = max(beforeMeetingLastVoiceAt ?? lastVoiceAt, lastVoiceAt)
        }
        guard let startedAt = beforeMeetingStartedAt else { return false }
        if !speaking, let lastVoiceAt = beforeMeetingLastVoiceAt, time - lastVoiceAt >= 3 {
            step = .favoriteSong
            return false
        }
        if !showedBeforeMeetingCuriosity, time - startedAt >= 1 {
            showedBeforeMeetingCuriosity = true
            return true
        }
        return false
    }

    private(set) var hasConversationAnswer = false
    private(set) var awaitsHappyPresentation = false
    private var conversationReactionAt: TimeInterval?
    private var conversationLastVoiceAt: TimeInterval?

    /// Let the song answer finish with three seconds of silence. Its two-second
    /// reaction hold starts only when Happy is actually committed to the eyes.
    mutating func updateConversation(at time: TimeInterval, lastVoiceAt: TimeInterval?, speaking: Bool) -> Bool {
        guard step == .favoriteSong || step == .dislikedFood else { return false }
        if let reactionAt = conversationReactionAt {
            if time - reactionAt >= 2 {
                step = step == .favoriteSong ? .dislikedFood : .prank
                resetConversation()
            }
            return false
        }
        if awaitsHappyPresentation { return false }
        if speaking { hasConversationAnswer = true }
        guard hasConversationAnswer else { return false }
        if let lastVoiceAt {
            conversationLastVoiceAt = max(conversationLastVoiceAt ?? lastVoiceAt, lastVoiceAt)
        } else if speaking || conversationLastVoiceAt == nil {
            conversationLastVoiceAt = time
        }
        guard !speaking, let lastVoiceAt = conversationLastVoiceAt,
              time - lastVoiceAt >= (step == .favoriteSong ? 3 : 1) else { return false }
        if step == .favoriteSong {
            awaitsHappyPresentation = true
        } else {
            conversationReactionAt = time
        }
        return true
    }

    mutating func happyWasPresented(at time: TimeInterval) {
        guard step == .favoriteSong, awaitsHappyPresentation else { return }
        awaitsHappyPresentation = false
        conversationReactionAt = time
    }

    private mutating func resetConversation() {
        awaitsHappyPresentation = false
        hasConversationAnswer = false
        conversationLastVoiceAt = nil
        conversationReactionAt = nil
    }

    var message: String? {
        switch step {
        case .waking: "양파카는 말을 할 수 없어요 소리와 행동으로 표현해요"
        case .memory: "양파카가 이 순간을 기억하고 싶어해요"
        case .photoNotice: "이 순간을 기억하려고 사진을 찍을게요"
        case .photoReassurance: "깜짝 놀라지 마세요~"
        case .greeting: "양파카에게 안녕이라고 인사해보세요"
        case .callName: "양파카라고 불러보세요"
        case .carrot: "당근을 iPhone 하단에 가져다대면 먹을 수 있어요"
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

    var canAdvanceManually: Bool { step != .finished && step != .skipped }

    var canGoBackManually: Bool { step != .waking && step != .skipped }

    mutating func goToPreviousStep() {
        switch step {
        case .waking, .skipped: return
        case .memory: step = .waking
        case .photoNotice: step = .memory
        case .photoReassurance: step = .photoNotice
        case .greeting: step = .photoReassurance
        case .callName: step = .greeting
        case .carrot: step = .callName
        case .eating, .beforeMeeting: step = .carrot
        case .favoriteSong: step = .beforeMeeting
        case .dislikedFood: step = .favoriteSong
        case .prank: step = .dislikedFood
        case .prankReaction, .finished: step = .prank
        }
        resetManualStepInput()
    }

    mutating func advanceToNextStep() {
        switch step {
        case .waking: step = .memory
        case .memory: step = .photoNotice
        case .photoNotice: step = .photoReassurance
        case .photoReassurance: step = .greeting
        case .greeting: step = .callName
        case .callName: step = .carrot
        case .carrot, .eating: step = .beforeMeeting
        case .beforeMeeting: step = .favoriteSong
        case .favoriteSong: step = .dislikedFood
        case .dislikedFood: step = .prank
        case .prank, .prankReaction: step = .finished
        case .finished, .skipped: return
        }
        resetManualStepInput()
    }

    private mutating func resetManualStepInput() {
        resetConversation()
        lastConversationUtteranceID = nil
        beforeMeetingStartedAt = nil
        beforeMeetingLastVoiceAt = nil
        showedBeforeMeetingCuriosity = false
    }

    mutating func finishPresentation() {
        if step == .waking { step = .memory }
        else if step == .memory { step = .photoNotice }
        else if step == .photoNotice { step = .photoReassurance }
        else if step == .photoReassurance { step = .greeting }
        else if step == .eating { step = .beforeMeeting }
        else if step == .prankReaction { step = .finished }
    }

    var expectsSpeech: Bool {
        switch step {
        case .greeting, .callName, .beforeMeeting, .favoriteSong, .dislikedFood: true
        default: false
        }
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

    /// A validated live name event advances without waiting for final transcription.
    mutating func receiveNameCall() {
        guard step == .callName else { return }
        step = .carrot
    }

    mutating func receiveSpeech(_ text: String, utteranceID: UInt64? = nil) {
        switch step {
        case .greeting:
            if GreetingRule.keywordCount(in: text) > 0 { step = .callName }
        case .callName:
            if OnboardingNameCallRule.isCall(text) { receiveNameCall() }
        case .beforeMeeting, .favoriteSong, .dislikedFood:
            guard text.contains(where: { $0.isLetter || $0.isNumber }),
                  utteranceID == nil || utteranceID != lastConversationUtteranceID else { return }
            lastConversationUtteranceID = utteranceID
            switch step {
            case .beforeMeeting: break
            default:
                guard conversationReactionAt == nil else { return }
                hasConversationAnswer = true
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
