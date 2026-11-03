import Foundation

nonisolated enum OnboardingStep: Int, CaseIterable {
    case introduction, empathy, seed, memory, naming

    var message: String {
        switch self {
        case .introduction: "당신의 이야기가 궁금한\n양파카예요."
        case .empathy: "오늘 있었던 일을 이야기하면,\n양파카는 표정으로 공감해요."
        case .seed: "당신의 이야기가 담긴 씨앗을\n양파카가 정원에서 키워요."
        case .memory: "양파카가 정성껏 키운 간식에는\n함께한 이야기가 담겨 있어요."
        case .naming: "앞으로 당신의 이야기에 귀 기울일\n양파카를 뭐라고 부를까요?"
        }
    }
}

/// Demonstration-only state. No inventory or daily quota is accessed here.
nonisolated struct OnboardingProgress {
    private(set) var step = OnboardingStep.introduction
    private(set) var elapsed: TimeInterval = 0
    private(set) var hasFed = false
    private(set) var feedingElapsed: TimeInterval = 0

    mutating func tick(_ delta: TimeInterval) {
        guard delta.isFinite, delta > 0 else { return }
        elapsed += delta
        if hasFed { feedingElapsed += delta }
    }

    func isReady(reduceMotion: Bool) -> Bool {
        switch step {
        case .introduction: elapsed >= (reduceMotion ? 0.4 : 5)
        case .empathy: elapsed >= (reduceMotion ? 1.5 : 4)
        case .seed: elapsed >= (reduceMotion ? 2 : 7)
        case .memory: hasFed && feedingElapsed >= (reduceMotion ? 2 : 4.5)
        case .naming: false
        }
    }

    mutating func next(reduceMotion: Bool) {
        guard isReady(reduceMotion: reduceMotion), let next = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        step = next
        elapsed = 0
    }

    mutating func feed() {
        guard step == .memory, !hasFed else { return }
        hasFed = true
        feedingElapsed = 0
    }

    mutating func skipToNaming() {
        step = .naming
        elapsed = 0
    }
}
