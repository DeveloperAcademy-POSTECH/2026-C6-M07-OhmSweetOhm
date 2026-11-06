// ListeningReaction.swift
// 경청 표정에 필요한 판단 데이터와 짧은 감정 문장 규칙을 정의합니다.
// 직접 명령에 대한 표정과 사용자의 이야기에 공감하는 표정을 구분합니다.
// 로컬 규칙은 명확한 짧은 표현만 처리합니다. 질문·인용 등은 반응을 제한하며 DEBUG 지연 기록에는 음성 원문을 넣지 않습니다.

import Foundation

// 사용자의 이야기에 대한 경청 반응과 판단 결과를 정의한다. 눈 애니메이션 자체는 표현 Controller가 담당한다.
/// 계속 듣기·축하·걱정·놀람·반응 보류 중 어떤 방식으로 응답할지 나타낸다.
nonisolated enum ListeningIntent: String, Codable, CaseIterable, Sendable {
    case listen, celebrate, concern, surprise, deferReaction = "defer"
}

/// 마이크의 음성 활동 감지 시각. 전사·모델 입력에는 포함하지 않는다.
nonisolated struct SpeechCaptureTiming: Sendable {
    let startedAt: TimeInterval?
    let endedAt: TimeInterval?
}

/// 전사 인식부터 판단·응답·표현 시작까지의 로컬 계측값. AI에 보내는 JSON에는 포함하지 않는다.
nonisolated struct ListeningFeedbackTiming: Sendable {
    let requestID: UInt64
    let recognizedAt: TimeInterval
    let startedAt: TimeInterval
    let receivedAt: TimeInterval
    var speechStartedAt: TimeInterval? = nil
    var speechEndedAt: TimeInterval? = nil
    var confirmedAt: TimeInterval? = nil

    var speechToOutput: TimeInterval? { speechStartedAt.map { max(0, receivedAt - $0) } }
    var speechEndToOutput: TimeInterval? { speechEndedAt.map { max(0, receivedAt - $0) } }

    var outputSummary: String {
        var lines: [String] = []
        if let speechToOutput { lines.append(String(format: "발화 시작 → 감정 출력 %.2f초", speechToOutput)) }
        if let speechEndToOutput { lines.append(String(format: "말끝 → 감정 출력 %.2f초", speechEndToOutput)) }
        if speechStartedAt == nil || speechEndedAt == nil { lines.append("음성 시작/끝 시각 미수집 · 전사 기준으로 측정") }
        if let confirmedAt, let speechEndedAt {
            lines.append(String(format: "말끝 → 발화 확정 %.2f초", max(0, confirmedAt - speechEndedAt)))
        }
        lines.append(String(format: "%@ → 판단 시작 %.2f초 · %@ %.2f초",
            confirmedAt == nil ? "전사" : "확정", max(0, startedAt - recognizedAt),
            requestID == 0 ? "로컬 판단" : "모델 판단", max(0, receivedAt - startedAt)))
        lines.append(String(format: "%@ → 감정 출력 %.2f초",
            confirmedAt == nil ? "전사" : "발화 확정", max(0, receivedAt - recognizedAt)))
        return lines.joined(separator: "\n")
    }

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

/// 경청 판단 결과. 일상 이야기에 대한 조용한 눈 반응을 직접 교감의 감정·소리·모터 반응과 구분한다.
nonisolated struct ListeningDecision: Codable, Sendable {
    /// 사용자 이야기인지, 양파카에게 직접 하는 말인지, 구분이 어려운지 나타낸다.
    enum Scope: String, Codable, CaseIterable { case story, petInteraction, uncertain }
    /// 의미가 완성됐는지 구분한다. 미완성·불확실한 이야기에는 성급하게 감정을 표현하지 않는다.
    enum Meaning: String, Codable, CaseIterable { case clear, unfinished, uncertain }
    let scope: Scope
    let intent: ListeningIntent
    let intensity: Double // 표현 강도: 0~1.
    let confidence: Double // 판단 신뢰도: 0~1.
    let petEmotion: String
    let summary: String
    let meaning: Meaning
    let evidence: String // 판단 근거로 사용한 전사 원문 구간.
    /// 앱이 정하는 표현 유효 기한. AI 입력·출력 JSON에는 포함하지 않는다.
    var validUntil: TimeInterval? = nil
    var timing: ListeningFeedbackTiming? = nil
    /// Local speech identity shared by provisional and final decisions; never model JSON.
    var utteranceID: UInt64? = nil
    // 로컬 유효 기한과 계측값은 직렬화 대상에서 제외한다.
    private enum CodingKeys: String, CodingKey {
        case scope, intent, intensity, confidence, petEmotion, summary, meaning, evidence
    }

    init(scope: Scope, intent: ListeningIntent, intensity: Double, confidence: Double,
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

    /// 수치 범위·텍스트 길이·감정 이름을 검사한다. 전사 근거와 최신성 검사는 별도로 수행한다.
    var isValid: Bool {
        intensity.isFinite && confidence.isFinite && (0 ... 1).contains(intensity)
            && (0 ... 1).contains(confidence) && summary.count <= 480 && evidence.count <= 120
            && Emotion.allCases.contains { $0.modelName == petEmotion }
    }

    /// 양파카에게 직접 한 말 중 신뢰도 0.7 이상의 비중립 감정만 반환한다.
    var directEmotion: Emotion? {
        guard scope == .petInteraction, confidence >= 0.7 else { return nil }
        return Emotion.allCases.first { $0.modelName == petEmotion && $0 != .idle }
    }

    /// 의미가 명확하고 신뢰도·강도 조건을 충족한 이야기만 경청 표정으로 변환한다.
    var storyEmotion: Emotion? {
        guard scope == .story, meaning == .clear, confidence >= 0.7, intensity > 0.1,
              intent != .listen, intent != .deferReaction else { return nil }
        if let emotion = Emotion.allCases.first(where: { $0.modelName == petEmotion }),
           [.happy, .angry, .surprised, .questioned, .disappointed, .expectation].contains(emotion) {
            return emotion
        }
        // 이야기 감정을 모두 idle로 반환하던 이전 형식은 반응 의도로 감정을 보완한다.
        guard petEmotion == "idle" else { return nil }
        switch intent {
        case .celebrate: return .happy
        case .concern: return .disappointed
        case .surprise: return .surprised
        default: return nil
        }
    }

    var expressiveIntent: ListeningIntent? {
        storyEmotion == nil ? nil : intent
    }

    /// 중립 경청은 정상 처리이며, 미완성·불확실·수치 부족과 구분해 표시한다.
    var nonExpressiveStatus: String {
        guard isValid else { return "표시 보류 · 판단 데이터 형식 오류" }
        if meaning == .unfinished { return "감정 보류 · 문장 미완성, 계속 듣는 중" }
        if meaning == .uncertain || scope == .uncertain {
            return "감정 보류 · 의미 또는 현재 발화 근거 불확실"
        }
        if confidence < 0.7 { return "감정 보류 · 판단 확신 기준 미달" }
        if scope == .story, intent == .listen { return "중립 경청 · 감정 표정 없이 듣기" }
        if intent == .deferReaction { return "감정 보류 · 모델이 반응 보류 선택" }
        if intensity <= 0.1 { return "감정 보류 · 표현 강도 기준 미달" }
        return "감정 보류 · 반응 범위 또는 표정 선택 불일치"
    }
}

/// 마지막 구간의 명시적인 감정 표현에 즉시 반응하는 제한된 로컬 규칙.
/// 인식 가능한 짧은 감정 문장에만 반응하며 복잡한 문맥은 추정하지 않는다.
nonisolated enum ImmediateFeelingRule {
    struct Feeling {
        let emotion: Emotion
        let evidence: String
    }

    static func emotion(in text: String) -> Emotion? {
        feeling(in: text)?.emotion
    }

    /// 이유 절 뒤에 화자가 직접 자기 감정을 말한 경우만 추출한다.
    /// 일반 이야기의 마지막 감정 단어만 떼어내거나 인용·정정을 추정하지 않는다.
    static func feelingAfterCause(in text: String) -> Feeling? {
        guard text.count <= 800, !text.contains(where: { "?？\"'“”‘’".contains($0) }),
              let subjects = try? NSRegularExpression(pattern: #"(?:^|\s)(나는|난|나)(?=\s)"#) else { return nil }
        for match in subjects.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let subject = Range(match.range(at: 1), in: text) else { continue }
            let prefix = text[..<subject.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            guard prefix.range(of: #"(?:해서|어서|아서|나서|때문에)[.!。！…,，]*$"#,
                               options: .regularExpression) != nil else { continue }
            let clause = String(text[subject.lowerBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let result = feeling(in: clause), result.evidence == clause { return result }
        }
        return nil
    }

    static func feeling(in text: String) -> Feeling? {
        // 질문·인용은 화자의 직접적인 감정으로 단정하지 않는다.
        guard text.count <= 800, !text.contains(where: { "?？\"'“”‘’".contains($0) }) else { return nil }
        // 서술어가 끝난 지점 등에서만 나눈다. "친구가 행복해"의 주어를 떼어
        // 사용자 자신의 "행복해"로 잘못 판정하지 않도록 한다.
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
        let pattern = #"^(?:나|나는|난|지금은|지금|이제는|이제|오늘|진짜|정말|너무|아주|조금|좀)*(행복해|행복했어|기뻐|기뻤어|슬퍼|슬펐어|화나|화났어|속상해|속상했어|서운해|걱정돼|놀랐어|궁금해|기대돼|설레|창피해|창피했어|괜찮아졌어|후회돼|후회되네|후회된다|후회됐어|후회되더라|후회해|후회스러워)(?:요)?$"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: compact, range: NSRange(compact.startIndex..., in: compact)),
              let range = Range(match.range(at: 1), in: compact) else { return nil }
        let emotion: Emotion
        switch String(compact[range]) {
        case "행복해", "행복했어", "기뻐", "기뻤어", "괜찮아졌어": emotion = .happy
        case "화나", "화났어": emotion = .angry
        case "슬퍼", "슬펐어", "속상해", "속상했어", "서운해", "걱정돼", "창피해", "창피했어",
             "후회돼", "후회되네", "후회된다", "후회됐어", "후회되더라", "후회해", "후회스러워": emotion = .disappointed
        case "놀랐어": emotion = .surprised
        case "궁금해": emotion = .questioned
        case "기대돼", "설레": emotion = .expectation
        default: return nil
        }
        return Feeling(emotion: emotion, evidence: clause)
    }
}

/// DEBUG에서 OSO_LATENCY_AUDIT=1일 때만 지연 계측을 파일에 기록한다.
/// 시각과 식별자만 저장하며 음성 원본이나 전사 내용은 기록하지 않는다.
@MainActor enum LatencyAudit {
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
