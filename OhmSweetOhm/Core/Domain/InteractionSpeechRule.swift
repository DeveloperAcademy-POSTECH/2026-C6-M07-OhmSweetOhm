import Foundation

/// Immediate keyword reactions used only in the free interaction mode.
nonisolated enum InteractionSpeechRule {
    static func emotion(for text: String) -> Emotion? {
        if text.contains("바보") { return .angry }
        if text.contains("사랑") || text.range(of: #"\blove[\s,!.?]+you\b"#,
            options: [.regularExpression, .caseInsensitive]) != nil { return .happy }
        return nil
    }
}
