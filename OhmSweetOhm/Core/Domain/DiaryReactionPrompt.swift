import Foundation

/// One session-level thought. Avoid rigid sentence-count commands: the device
/// ablation reproduced guardrail errors for that instruction on benign speech.
nonisolated enum DiaryReactionPrompt {
    static let instructions = "친구와 편안하게 한국어로 대화해."

    static func make(story: String, interactions: [String]) -> String {
        "친구가 이렇게 말했어: " + story
            + (interactions.isEmpty ? "" : "\n함께 겪은 일: " + interactions.joined(separator: " "))
            + "\n이 말을 듣고 너는 뭐가 궁금해? 혼잣말로 적어줘."
    }
}
