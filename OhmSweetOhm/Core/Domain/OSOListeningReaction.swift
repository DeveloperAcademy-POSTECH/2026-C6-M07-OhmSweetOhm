import Foundation

nonisolated enum OSOListeningIntent: String, Codable, CaseIterable, Sendable {
    case listen, celebrate, concern, surprise, deferReaction = "defer"
}

/// Local timestamps only; excluded from the model's JSON contract.
nonisolated struct OSOListeningFeedbackTiming: Sendable {
    let requestID: UInt64
    let recognizedAt: TimeInterval
    let startedAt: TimeInterval
    let receivedAt: TimeInterval

    func summary(displayedAt: TimeInterval?) -> String {
        let preparation = max(0, startedAt - recognizedAt) * 1000
        let inference = max(0, receivedAt - startedAt) * 1000
        var result = requestID == 0
            ? String(format: "로컬 · 인식→판단 %.0fms", preparation)
            : String(format: "#%llu · 인식→판단 %.0fms · 판단→응답 %.0fms", requestID, preparation, inference)
        if let displayedAt {
            result += String(format: " · 응답→표시 시작 %.0fms · 전사→표시 시작 %.0fms",
                max(0, displayedAt - receivedAt) * 1000, max(0, displayedAt - recognizedAt) * 1000)
        }
        return result
    }
}

/// A conversational eye cue is deliberately separate from a full pet emotion.
nonisolated struct OSOListeningDecision: Codable, Sendable {
    enum Scope: String, Codable, CaseIterable { case story, petInteraction, uncertain }
    enum Meaning: String, Codable, CaseIterable { case clear, unfinished, uncertain }
    let scope: Scope
    let intent: OSOListeningIntent
    let intensity: Double
    let confidence: Double
    let petEmotion: String
    let summary: String
    let meaning: Meaning
    let evidence: String
    /// Local presentation deadline, never supplied by the model or sent to it.
    var validUntil: TimeInterval? = nil
    var timing: OSOListeningFeedbackTiming? = nil
    private enum CodingKeys: String, CodingKey {
        case scope, intent, intensity, confidence, petEmotion, summary, meaning, evidence
    }

    init(scope: Scope, intent: OSOListeningIntent, intensity: Double, confidence: Double,
         petEmotion: String, summary: String, meaning: Meaning = .clear, evidence: String = "") {
        self.scope = scope
        self.intent = intent
        self.intensity = intensity
        self.confidence = confidence
        self.petEmotion = petEmotion
        self.summary = summary
        self.meaning = meaning
        self.evidence = evidence
    }

    var isValid: Bool {
        intensity.isFinite && confidence.isFinite && (0 ... 1).contains(intensity)
            && (0 ... 1).contains(confidence) && summary.count <= 480 && evidence.count <= 120
            && OSOEmotion.allCases.contains { $0.modelName == petEmotion }
    }

    var directEmotion: OSOEmotion? {
        guard scope == .petInteraction, confidence >= 0.7 else { return nil }
        return OSOEmotion.allCases.first { $0.modelName == petEmotion && $0 != .idle }
    }

    var storyEmotion: OSOEmotion? {
        guard scope == .story, meaning == .clear, confidence >= 0.7, intensity > 0.1,
              intent != .listen, intent != .deferReaction else { return nil }
        if let emotion = OSOEmotion.allCases.first(where: { $0.modelName == petEmotion }),
           [.happy, .angry, .surprised, .questioned, .disappointed, .expectation].contains(emotion) {
            return emotion
        }
        // Compatibility for earlier decisions that used idle for every story.
        guard petEmotion == "idle" else { return nil }
        switch intent {
        case .celebrate: return .happy
        case .concern: return .disappointed
        case .surprise: return .surprised
        default: return nil
        }
    }

    var expressiveIntent: OSOListeningIntent? {
        storyEmotion == nil ? nil : intent
    }
}

/// A deliberately narrow fast path for explicit first-person feeling phrases.
/// Full stories, questions, quotations and negations remain model decisions.
nonisolated enum OSOImmediateFeelingRule {
    static func emotion(in text: String) -> OSOEmotion? {
        guard text.count <= 64, !text.contains(where: { "?？\"'“”‘’".contains($0) }) else { return nil }
        let compact = text.filter { !$0.isWhitespace && !".!。！…".contains($0) }
        let pattern = #"^(?:나|나는|난|지금|오늘|진짜|정말|너무|아주|조금)*(행복해|행복했어|기뻐|기뻤어|화나|화났어|속상해|속상했어|서운해|걱정돼|놀랐어|궁금해|기대돼|설레)$"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: compact, range: NSRange(compact.startIndex..., in: compact)),
              let range = Range(match.range(at: 1), in: compact) else { return nil }
        switch String(compact[range]) {
        case "행복해", "행복했어", "기뻐", "기뻤어": return .happy
        case "화나", "화났어": return .angry
        case "속상해", "속상했어", "서운해", "걱정돼": return .disappointed
        case "놀랐어": return .surprised
        case "궁금해": return .questioned
        case "기대돼", "설레": return .expectation
        default: return nil
        }
    }
}

/// Opt-in diagnostic capture; stores timestamps/IDs only, never audio or text.
@MainActor enum OSOLatencyAudit {
    private static var initialized = false
    static func record(_ stage: String, at time: TimeInterval = ProcessInfo.processInfo.systemUptime,
                       utterance: UInt64? = nil, request: UInt64? = nil) {
#if DEBUG
        guard ProcessInfo.processInfo.environment["OSO_LATENCY_AUDIT"] == "1" else { return }
        let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches/oso-latency-audit.jsonl")
        if !initialized {
            initialized = true
            FileManager.default.createFile(atPath: file.path, contents: nil)
        }
        var event: [String: Any] = ["stage": stage, "uptime": time]
        if let utterance { event["utterance"] = utterance }
        if let request { event["request"] = request }
        guard var data = try? JSONSerialization.data(withJSONObject: event, options: .sortedKeys) else { return }
        data.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
#endif
    }
}
