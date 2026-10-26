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

/// A narrow fast path for the latest explicit feeling clause. Earlier events
/// remain context for the model; they must not hide a short, current feeling.
nonisolated enum OSOImmediateFeelingRule {
    struct Feeling {
        let emotion: OSOEmotion
        let evidence: String
    }

    static func emotion(in text: String) -> OSOEmotion? {
        feeling(in: text)?.emotion
    }

    static func feeling(in text: String) -> Feeling? {
        guard text.count <= 800, !text.contains(where: { "?？\"'“”‘’".contains($0) }) else { return nil }
        // Split only after a completed predicate or an explicit received-help
        // clause, not arbitrary words: "친구가 행복해" must never become "행복해".
        let boundaries = #"(?:\S+(?:어|아|워|뻐|퍼|해|돼|다|네|야|죠|거든)(?:요)?|\S*해줘서)(?:[.!。！…,，]+|(?=\s|$))|[.!。！…]+"#
        guard let boundary = try? NSRegularExpression(pattern: boundaries) else { return nil }
        var start = text.startIndex
        for match in boundary.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text),
                  !text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            start = range.upperBound
        }
        let clause = String(text[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard clause.count <= 64 else { return nil }
        let compact = clause.filter { !$0.isWhitespace && !".!。！…,，".contains($0) }
        let pattern = #"^(?:나|나는|난|지금은|지금|이제는|이제|오늘|진짜|정말|너무|아주|조금|좀)*(행복해|행복했어|기뻐|기뻤어|화나|화났어|속상해|속상했어|서운해|걱정돼|놀랐어|궁금해|기대돼|설레|창피해|창피했어|괜찮아졌어)(?:요)?$"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: compact, range: NSRange(compact.startIndex..., in: compact)),
              let range = Range(match.range(at: 1), in: compact) else { return nil }
        let emotion: OSOEmotion
        switch String(compact[range]) {
        case "행복해", "행복했어", "기뻐", "기뻤어", "괜찮아졌어": emotion = .happy
        case "화나", "화났어": emotion = .angry
        case "속상해", "속상했어", "서운해", "걱정돼", "창피해", "창피했어": emotion = .disappointed
        case "놀랐어": emotion = .surprised
        case "궁금해": emotion = .questioned
        case "기대돼", "설레": emotion = .expectation
        default: return nil
        }
        return Feeling(emotion: emotion, evidence: clause)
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
