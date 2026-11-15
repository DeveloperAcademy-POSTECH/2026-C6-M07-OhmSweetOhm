import CoreML
import Foundation
import NaturalLanguage

nonisolated enum SpeechClassifierModel: String, CaseIterable, Identifiable, Sendable {
    case standard, context
    var id: String { rawValue }
    var title: String { self == .standard ? "기존 감정 모델" : "문맥 감정 모델" }
    var resourceName: String { self == .standard ? "SentimentalAnalysis" : "SentimentalAnalysis_Context" }
}

/// NLModel preserves the tokenizer used by the Create ML text classifier.
/// Loading and prediction stay on this actor, away from the main UI actor.
actor CreateMLSpeechClassifier {
    private var models: [URL: NLModel] = [:]

    func predict(_ text: String, modelURL: URL) throws -> [String: Double] {
        try Task.checkCancellation()
        let key = modelURL.standardizedFileURL
        let model: NLModel
        if let cached = models[key] {
            model = cached
        } else {
            model = try NLModel(mlModel: MLModel(contentsOf: key))
            models[key] = model
        }
        let scores = model.predictedLabelHypotheses(for: text, maximumCount: 6)
        try Task.checkCancellation()
        return scores
    }
}

/// User sentiment → the pet's empathetic expression. No firmware codes are changed.
nonisolated enum SpeechLabelReactionMapper {
    static let emotions: [String: Emotion] = [
        "슬픔": .disappointed, "분노": .angry, "당황": .surprised,
        "상처": .disappointed, "불안": .questioned, "기쁨": .happy,
    ]
    // Initial rejection policy, not calibrated accuracy. The model has no neutral class.
    static let minimumScore = 0.7
    static let minimumMargin = 0.15

    struct Result: Sendable {
        let label: String?
        let score: Double
        let margin: Double
        let decision: ListeningDecision
        let status: String
    }

    static func map(scores: [String: Double], text: String, isFinal: Bool) -> Result {
        let ranked = scores.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        let best = ranked.first
        let score = best?.value ?? 0
        let margin = score - (ranked.dropFirst().first?.value ?? 0)
        func deferred(_ status: String, unfinished: Bool = false) -> Result {
            Result(label: best?.key, score: score, margin: margin,
                   decision: ListeningDecision(scope: .uncertain, intent: .deferReaction,
                       intensity: 0, confidence: 0, petEmotion: "idle", summary: "",
                       meaning: unfinished ? .unfinished : .uncertain), status: status)
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return deferred("빈 발화")
        }
        guard !scores.isEmpty, scores.allSatisfy({ emotions[$0.key] != nil && $0.value.isFinite && (0...1).contains($0.value) }),
              let label = best?.key, let emotion = emotions[label] else {
            return deferred("미등록 라벨 또는 잘못된 점수")
        }
        if isFinal, let feeling = FinalSpeechEmotionRule.match(in: text) {
            let decision = decision(emotion: feeling.emotion, confidence: 1, evidence: feeling.evidence)
            return Result(label: best?.key, score: score, margin: margin, decision: decision,
                          status: "말끝 키워드 → \(feeling.emotion.modelName)")
        }
        guard score >= minimumScore, margin >= minimumMargin else {
            return deferred("점수 또는 1·2순위 차이 부족 · 경청 유지")
        }
        return Result(label: label, score: score, margin: margin,
            decision: decision(emotion: emotion, confidence: score, evidence: String(text.suffix(120))),
            status: "\(isFinal ? "최종 ML" : "실시간 ML") · \(label) → \(emotion.modelName)")
    }

    private static func decision(emotion: Emotion, confidence: Double, evidence: String) -> ListeningDecision {
        let intent: ListeningIntent
        switch emotion {
        case .happy, .expectation: intent = .celebrate
        case .surprised: intent = .surprise
        case .idle: intent = .listen
        default: intent = .concern
        }
        return ListeningDecision(scope: .story, intent: intent, intensity: emotion == .idle ? 0 : 0.5,
                confidence: confidence, petEmotion: emotion.modelName, summary: "", evidence: evidence)
    }
}

/// At the end of an utterance, the last explicit feeling wins over the preview.
/// Quoted/third-person feelings are not evidence of the user's own emotion.
nonisolated enum FinalSpeechEmotionRule {
    struct Match: Sendable {
        let emotion: Emotion
        let evidence: String
    }

    static func match(in text: String) -> Match? {
        let separators = #"[.!?。！？\n]+|(?:근데|그런데|하지만|사실은|지금은|이제는|결국|그게 아니라|다가|지만)"#
        guard let separator = try? NSRegularExpression(pattern: separators) else { return nil }
        var clauses: [String] = []
        var start = text.startIndex
        for item in separator.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(item.range, in: text) else { continue }
            clauses.append(String(text[start..<range.lowerBound]) + (text[range].contains("?") || text[range].contains("？") ? "?" : ""))
            start = range.upperBound
        }
        clauses.append(String(text[start...]))
        let patterns: [(String, Emotion)] = [
            (#"아무\s*느낌\s*없|별\s*느낌\s*없|아무렇지\s*않|괜찮아(?!졌)|평범해|그냥\s*그래|그저\s*그래"#, .idle),
            (#"기분\s*(?:안|별로)\s*좋|기분이\s*(?:안|별로)\s*좋"#, .disappointed),
            (#"행복|기쁘|기뻐|기뻤|기쁨|신나|신났|즐거|재밌|재미있|기분(?:이)?\s*좋|다행|마음(?:이)?\s*(?:놓|편)|안심"#, .happy),
            (#"슬프|슬퍼|슬펐|속상|서운|상처받|상처를\s*받|허전|외로|후회|우울|실망"#, .disappointed),
            (#"화가?\s*(?:나|났|난)|짜증|억울|분노"#, .angry),
            (#"깜짝|놀라|놀랐|당황|당혹"#, .surprised),
            (#"불안|걱정|긴장|무서|두려|궁금"#, .questioned),
            (#"기대|설레|설렜|기다려"#, .expectation),
        ]
        for raw in clauses.reversed() {
            var clause = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clause.isEmpty else { continue }
            if clause.contains(where: { "?？\"'“”‘’".contains($0) }) || clause.contains("라고") || clause.contains("다고") { continue }
            // If there is an explicit self clause, use it; otherwise skip third-person reports.
            if let subject = clause.range(of: #"(?:^|\s)(?:나는|난|나)(?=\s)"#, options: .regularExpression) {
                clause = String(clause[subject.lowerBound...])
            } else if clause.range(of: #"(?:친구|엄마|아빠|동생|언니|오빠|누나|형|선생님|주인공|그 사람)(?:이|가|은|는)"#, options: .regularExpression) != nil,
                      clause.range(of: #"\S+서\s|때문"#, options: .regularExpression) == nil {
                continue
            }
            var latest: (offset: Int, match: Match)?
            for (pattern, emotion) in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                for item in regex.matches(in: clause, range: NSRange(clause.startIndex..., in: clause)) {
                    guard let range = Range(item.range, in: clause) else { continue }
                    let before = String(clause[..<range.lowerBound].suffix(5))
                    let after = String(clause[range.upperBound...].prefix(14))
                    let negated = before.range(of: #"(?:안|못)\s*$"#, options: .regularExpression) != nil
                        || after.range(of: #"^[^\s,.!?]{0,5}(?:지\s*않|진\s*않|지는\s*않|지\s*못)|^\s*(?:은|는|건|게|한\s*건|난\s*건)?\s*아니"#, options: .regularExpression) != nil
                    let offset = clause.distance(from: clause.startIndex, to: range.lowerBound)
                    if latest == nil || offset > latest!.offset {
                        latest = (offset, Match(emotion: negated ? .idle : emotion, evidence: String(clause.suffix(120))))
                    }
                }
            }
            if let latest { return latest.match }
        }
        return nil
    }
}
