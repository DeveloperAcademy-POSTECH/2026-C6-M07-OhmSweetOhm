// EmotionContext.swift
// 문맥 판단에 전달할 입력과 모델 결과를 기존 경청 표정 데이터로 변환합니다.
// 최근 확정 발화는 세 개, 현재 문장은 800자로 제한합니다. 과거 입력을 모델 세션에 무한히 누적하지 않습니다.
// 감정 표현은 현재 발화에 실제로 있는 근거가 있어야 허용합니다. 구조화된 결과도 의미가 정확하다는 보장은 없습니다.

import Foundation

nonisolated struct EmotionContext: Codable, Sendable {
    struct Turn: Codable, Sendable {
        let utterance: String
        let petReaction: String?
    }

    let requestID: UInt64?
    let utterance: String
    let latestSegment: String?
    let speechFinal: Bool
    let previousTurns: [Turn]
    let currentPetEmotion: String

    static func decode(_ prompt: String) throws -> EmotionContext {
        let data = Data(prompt.utf8)
        let input = try JSONDecoder().decode(EmotionContext.self, from: data)
        var latestSegment: String?
        if let segment = input.latestSegment {
            latestSegment = String(segment.suffix(800))
        }
        var previousTurns: [Turn] = []
        for turn in input.previousTurns.suffix(3) {
            previousTurns.append(Turn(utterance: String(turn.utterance.suffix(140)), petReaction: turn.petReaction))
        }
        return EmotionContext(
            requestID: input.requestID,
            utterance: String(input.utterance.suffix(800)),
            latestSegment: latestSegment,
            speechFinal: input.speechFinal,
            previousTurns: previousTurns,
            currentPetEmotion: input.currentPetEmotion)
    }

    func modelPrompt() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// 모델에는 의미 판단용 데이터만 전달한다. 원본 문맥은 진단·최신성 검사에 유지한다.
    func appleModelPrompt() throws -> String {
        struct Payload: Encodable {
            let utterance: String
            let latestSegment: String?
            let previousTurns: [Turn]
            let currentPetEmotion: String
        }
        let text = String(utterance.suffix(800))
        let segment = latestSegment.map { String($0.suffix(800)) }
        let payload = Payload(
            utterance: text,
            latestSegment: segment == text || segment?.isEmpty == true ? nil : segment,
            previousTurns: previousTurns.suffix(1).map {
                Turn(utterance: String($0.utterance.suffix(140)), petReaction: $0.petReaction)
            },
            currentPetEmotion: currentPetEmotion)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(payload), as: UTF8.self)
    }

    var historyDescription: String {
        if previousTurns.isEmpty {
            return "이전 확정 발화 없음"
        }
        var lines: [String] = []
        for (index, turn) in previousTurns.enumerated() {
            lines.append("\(index + 1). \(turn.utterance)")
        }
        return lines.joined(separator: "\n")
    }
}

nonisolated struct ContextEmotionJudgment: Sendable {
    enum State: String, Sendable {
        case story, petInteraction, neutral, unfinished, uncertain
    }

    let state: State
    let emotion: Emotion
    let evidence: String
    let explanation: String

    /// 확정된 직접 감정 문장 또는 이유 절 뒤의 명시적 자기 감정만 보정한다.
    func completedFeeling(for input: EmotionContext) -> ImmediateFeelingRule.Feeling? {
        let needsCorrection = state == .unfinished || state == .neutral || (state == .story && emotion == .idle)
        guard needsCorrection, input.speechFinal else { return nil }
        if let feeling = ImmediateFeelingRule.feeling(in: input.utterance),
           feeling.evidence == input.utterance.trimmingCharacters(in: .whitespacesAndNewlines) {
            return feeling
        }
        return ImmediateFeelingRule.feelingAfterCause(in: input.utterance)
    }

    func listeningDecision(for input: EmotionContext) -> ListeningDecision {
        if let feeling = completedFeeling(for: input) {
            return ContextEmotionJudgment(state: .story, emotion: feeling.emotion,
                evidence: feeling.evidence, explanation: "확정된 직접 감정 표현의 미완성·중립 오판 보정")
                .listeningDecision(for: input)
        }
        if state == .unfinished || state == .uncertain {
            return deferredDecision()
        }
        if state == .neutral {
            let quote = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard emotion == .idle, !quote.isEmpty, quote.count <= 120,
                  input.utterance.contains(quote) else { return deferredDecision() }
            return ListeningDecision(scope: .story, intent: .listen, intensity: 0,
                                     confidence: 1, petEmotion: "idle", summary: "", evidence: quote)
        }
        if emotion == .idle {
            return ListeningDecision(scope: .story, intent: .listen, intensity: 0,
                                     confidence: 1, petEmotion: "idle", summary: "", evidence: "")
        }
        let evidence = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !evidence.isEmpty, evidence.count <= 120, input.utterance.contains(evidence) else {
            return deferredDecision()
        }
        let intent: ListeningIntent
        switch emotion {
        case .happy, .expectation: intent = .celebrate
        case .surprised: intent = .surprise
        default: intent = .concern
        }
        if state == .story {
            let storyEmotions: [Emotion] = [.happy, .surprised, .questioned, .disappointed, .angry, .expectation]
            guard storyEmotions.contains(emotion) else { return deferredDecision() }
        }
        // 1은 구조·근거 검사를 통과했다는 내부 허용값입니다. 모델의 정답 확률이 아닙니다.
        let scope: ListeningDecision.Scope
        if state == .story {
            scope = .story
        } else {
            scope = .petInteraction
        }
        return ListeningDecision(scope: scope,
                                 intent: intent, intensity: 0.5, confidence: 1,
                                 petEmotion: emotion.modelName, summary: "", evidence: evidence)
    }

    private func deferredDecision() -> ListeningDecision {
        let meaning: ListeningDecision.Meaning
        if state == .unfinished {
            meaning = .unfinished
        } else {
            meaning = .uncertain
        }
        return ListeningDecision(scope: .uncertain, intent: .deferReaction, intensity: 0,
                                 confidence: 0, petEmotion: "idle", summary: "",
                                 meaning: meaning, evidence: "")
    }
}
