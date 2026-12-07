// AppleContextChecks.swift
// 모델을 호출하지 않고 입력 길이 제한·원문 근거·로컬/AI 분리·이전 응답 폐기를 검사합니다.
// 실제 모델이 한국어 문맥을 얼마나 잘 이해하는지와 iPhone 응답 시간은 실기기 비교 화면에서 확인해야 합니다.

import Foundation

@MainActor
private final class WaitingContextReasoner {
    var prompts: [String] = []
    var answers: [CheckedContinuation<ListeningDecision, Error>] = []

    func infer(_ prompt: String) async throws -> ListeningDecision {
        prompts.append(prompt)
        return try await withCheckedThrowingContinuation { answers.append($0) }
    }

    func answer(_ result: ListeningDecision) {
        answers.removeFirst().resume(returning: result)
    }
}

@main
struct AppleContextChecks {
    @MainActor static func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        preconditionFailure("Expected asynchronous state was not reached")
    }

    static func input(_ text: String) -> EmotionContext {
        EmotionContext(requestID: 1, utterance: text, latestSegment: text,
                       speechFinal: true, previousTurns: [], currentPetEmotion: "idle")
    }

    static func judgment(_ emotion: Emotion, evidence: String,
                         state: ContextEmotionJudgment.State = .story) -> ContextEmotionJudgment {
        ContextEmotionJudgment(state: state, emotion: emotion,
                               evidence: evidence, explanation: "테스트용 판단")
    }

    @MainActor static func main() async throws {
        let measured = ListeningFeedbackTiming(requestID: 7, recognizedAt: 13.5,
            startedAt: 13.7, receivedAt: 15, speechStartedAt: 10, speechEndedAt: 13, confirmedAt: 13.5)
        precondition(measured.speechToOutput == 5 && measured.speechEndToOutput == 2)
        precondition(measured.outputSummary.contains("발화 시작 → 감정 출력 5.00초"))
        precondition(measured.outputSummary.contains("말끝 → 발화 확정 0.50초"))
        precondition(measured.outputSummary.contains("모델 판단 1.30초"))
        let textOnly = ListeningFeedbackTiming(requestID: 8, recognizedAt: 10, startedAt: 11, receivedAt: 12)
        precondition(textOnly.speechToOutput == nil && textOnly.speechEndToOutput == nil)
        precondition(textOnly.outputSummary.contains("미수집"))
        // 0.5초 이전에는 확정하지 않으며, 새 음성·전사가 오면 경계를 다시 잡는다.
        precondition(SpeechCompletionPolicy.remainingDelay(lastTranscriptAt: 1, lastVoiceAt: 1, at: 1.49) > 0)
        precondition(SpeechCompletionPolicy.remainingDelay(lastTranscriptAt: 1, lastVoiceAt: 1, at: 1.5) == 0)
        precondition(SpeechCompletionPolicy.remainingDelay(lastTranscriptAt: 1.4, lastVoiceAt: 1, at: 1.5) > 0)
        precondition(SpeechCompletionPolicy.remainingDelay(lastTranscriptAt: 1, lastVoiceAt: 1.4, at: 1.5) > 0)
        precondition(SpeechCompletionPolicy.remainingDelay(lastTranscriptAt: 1.4, lastVoiceAt: 1.4, at: 1.9) == 0)
        precondition(SpeechPhrasePolicy.canInterpretDuringSpeech("너무 행복해서"))
        precondition(!SpeechPhrasePolicy.canInterpretDuringSpeech("오늘 발표를 마쳐서"))
        let example = input("발표하다가 말을 잊었어. 지금은 마음이 놓였어.")
        let relief = judgment(.happy, evidence: "지금은 마음이 놓였어").listeningDecision(for: example)
        precondition(relief.storyEmotion == .happy)
        precondition(judgment(.happy, evidence: "말하지 않은 근거").listeningDecision(for: example).meaning == .uncertain)
        precondition(judgment(.happy, evidence: "", state: .unfinished).listeningDecision(for: example).storyEmotion == nil)
        precondition(judgment(.angry, evidence: "마음이 놓였어", state: .uncertain).listeningDecision(for: example).storyEmotion == nil)
        precondition(judgment(.dizzy, evidence: "마음이 놓였어").listeningDecision(for: example).storyEmotion == nil)
        precondition(judgment(.idle, evidence: "").listeningDecision(for: example).intent == .listen)

        // 모델이 직접 감정 문장을 unfinished로 잘못 반환해도 앱의 확정을 취소하지 않는다.
        let wrongUnfinished = judgment(.idle, evidence: "", state: .unfinished)
        for phrase in ["나 슬퍼", "슬퍼", "나는 슬퍼요", "나 너무 슬퍼", "나 슬펐어", "나 슬퍼."] {
            let sadness = wrongUnfinished.listeningDecision(for: input(phrase))
            precondition(sadness.meaning == .clear && sadness.storyEmotion == .disappointed, phrase)
            precondition(sadness.evidence == phrase)
        }
        for phrase in ["친구가 슬퍼", "나 안 슬퍼", "슬퍼?", "나 슬퍼 근데", "친구가 ‘나 슬퍼’라고 했어",
                       "나 슬퍼. 나는 행복해", "좋았는데 사실은"] {
            precondition(wrongUnfinished.listeningDecision(for: input(phrase)).meaning == .unfinished, phrase)
        }
        let partialSadness = EmotionContext(requestID: 1, utterance: "나 슬퍼", latestSegment: "나 슬퍼",
            speechFinal: false, previousTurns: [], currentPetEmotion: "idle")
        precondition(wrongUnfinished.listeningDecision(for: partialSadness).meaning == .unfinished)
        precondition(judgment(.idle, evidence: "", state: .uncertain)
            .listeningDecision(for: input("나 슬퍼")).meaning == .uncertain)

        // 명확한 감정을 neutral/idle 또는 story/idle로 오판해도 중립 경청으로 버리지 않는다.
        for state in [ContextEmotionJudgment.State.neutral, .story, .unfinished] {
            let wrongNeutral = judgment(.idle, evidence: "", state: state)
            for (phrase, expected) in [("나 행복해", Emotion.happy), ("나는 행복해요", .happy),
                                       ("난 정말 행복해", .happy), ("나 슬퍼", .disappointed),
                                       ("나 화나", .angry), ("나 기대돼", .expectation),
                                       ("후회되네", .disappointed), ("후회되네요", .disappointed),
                                       ("나 정말 후회돼", .disappointed), ("후회된다", .disappointed),
                                       ("후회됐어", .disappointed), ("후회되더라", .disappointed),
                                       ("후회해", .disappointed), ("후회스러워", .disappointed)] {
                let corrected = wrongNeutral.listeningDecision(for: input(phrase))
                precondition(corrected.storyEmotion == expected && corrected.meaning == .clear, phrase)
                precondition(corrected.evidence == phrase)
            }
            for phrase in ["나는 안 행복해", "친구가 행복해", "나 행복해?", "나 행복해 근데", "나 행복해. 사실은 슬퍼",
                           "후회하지 않아", "안 후회돼", "친구가 후회되네", "후회되네?",
                           "친구가 ‘후회되네’라고 했어", "후회되네 근데", "후회되네. 지금은 괜찮아"] {
                precondition(wrongNeutral.completedFeeling(for: input(phrase)) == nil, phrase)
            }
            let partialHappy = EmotionContext(requestID: 1, utterance: "나 행복해", latestSegment: "나 행복해",
                speechFinal: false, previousTurns: [], currentPetEmotion: "idle")
            precondition(wrongNeutral.completedFeeling(for: partialHappy) == nil)
        }
        let happyEyes = EmotionPresentationController()
        happyEyes.start(reducesMotion: true)
        happyEyes.presentListeningReaction(judgment(.idle, evidence: "나 행복해", state: .neutral)
            .listeningDecision(for: input("나 행복해")))
        precondition(happyEyes.listeningEmotion == .happy && happyEyes.listeningReactionWeight == 1)
        happyEyes.stop()

        for state in [ContextEmotionJudgment.State.neutral, .story, .unfinished] {
            let modelNeutral = judgment(.idle, evidence: "", state: state)
            for (phrase, emotion, quote) in [
                ("이상한 짓 해서 나 너무 슬펐어", Emotion.disappointed, "나 너무 슬펐어"),
                ("친구가 이상한 짓 해서 나는 너무 슬펐어", .disappointed, "나는 너무 슬펐어"),
                ("좋은 일이 있어서 나 정말 행복해", .happy, "나 정말 행복해")
            ] {
                let result = modelNeutral.listeningDecision(for: input(phrase))
                precondition(result.storyEmotion == emotion && result.evidence == quote, phrase)
            }
            for phrase in ["이상한 짓 해서 친구가 너무 슬펐어", "이상한 짓 해서 나 안 슬펐어",
                           "이상한 짓 해서 나 너무 슬펐어?", "친구가 말하길 나 너무 슬펐어",
                           "이상한 짓 해서 ‘나 너무 슬펐어’라고 했어", "이상한 짓 해서 나 슬펐어 근데 지금은 괜찮아"] {
                precondition(modelNeutral.completedFeeling(for: input(phrase)) == nil, phrase)
            }
        }

        let sadnessEyes = EmotionPresentationController()
        sadnessEyes.start(reducesMotion: true)
        sadnessEyes.presentListeningReaction(wrongUnfinished.listeningDecision(for: input("나 슬퍼")))
        precondition(sadnessEyes.listeningEmotion == .disappointed && sadnessEyes.listeningReactionWeight == 1)
        sadnessEyes.stop()

        let neutralInput = input("오늘 도서관에 다녀왔어")
        let neutral = judgment(.idle, evidence: "도서관에 다녀왔어", state: .neutral)
            .listeningDecision(for: neutralInput)
        precondition(neutral.meaning == .clear && neutral.intent == .listen && neutral.storyEmotion == nil)
        precondition(neutral.nonExpressiveStatus.contains("중립 경청"))
        precondition(judgment(.happy, evidence: "도서관에 다녀왔어", state: .neutral)
            .listeningDecision(for: neutralInput).meaning == .uncertain)
        precondition(judgment(.idle, evidence: "없는 근거", state: .neutral)
            .listeningDecision(for: neutralInput).meaning == .uncertain)
        precondition(judgment(.idle, evidence: "", state: .unfinished)
            .listeningDecision(for: example).nonExpressiveStatus.contains("문장 미완성"))
        precondition(judgment(.idle, evidence: "", state: .uncertain)
            .listeningDecision(for: example).nonExpressiveStatus.contains("근거 불확실"))
        let lowConfidence = ListeningDecision(scope: .story, intent: .concern, intensity: 0.5,
            confidence: 0.6, petEmotion: "disappointed", summary: "")
        let lowIntensity = ListeningDecision(scope: .story, intent: .concern, intensity: 0.1,
            confidence: 0.9, petEmotion: "disappointed", summary: "")
        precondition(lowConfidence.nonExpressiveStatus.contains("확신 기준 미달"))
        precondition(lowIntensity.nonExpressiveStatus.contains("강도 기준 미달"))

        let regretPreview = EmotionContext(requestID: 1, utterance: "후회되네", latestSegment: "후회되네",
            speechFinal: false, previousTurns: [], currentPetEmotion: "idle")
        precondition(judgment(.idle, evidence: "후회되네", state: .neutral)
            .listeningDecision(for: regretPreview).storyEmotion == nil,
            "Regret correction must still wait for finalized speech")

        // 중립 결과도 실제 표시 경로에서 시선 반응과 요청 번호를 남긴다.
        let neutralEyes = EmotionPresentationController()
        neutralEyes.start(reducesMotion: true)
        var timedNeutral = neutral
        let neutralAt = ProcessInfo.processInfo.systemUptime
        timedNeutral.timing = ListeningFeedbackTiming(requestID: 54, recognizedAt: neutralAt,
                                                      startedAt: neutralAt, receivedAt: neutralAt)
        neutralEyes.presentListeningReaction(timedNeutral)
        precondition(neutralEyes.listeningGazeWeight == 1 && neutralEyes.lastPresentedListeningRequestID == 54)
        precondition(neutralEyes.listeningReactionWeight == 0 && neutralEyes.soundCueID == 0)
        precondition(neutralEyes.listeningReactionStatus.contains("중립 경청"))
        neutralEyes.presentListeningReaction(judgment(.idle, evidence: "", state: .unfinished)
            .listeningDecision(for: example))
        precondition(neutralEyes.listeningReactionStatus.contains("문장 미완성"))
        neutralEyes.stop()

        let nodEyes = EmotionPresentationController()
        nodEyes.start()
        nodEyes.presentListeningReaction(neutral)
        try await waitUntil { nodEyes.listeningNodOffset > 0 }
        precondition(nodEyes.listeningReactionStatus.contains("끄덕임"))
        precondition(nodEyes.soundCueID == 0 && nodEyes.listeningReactionWeight == 0)
        nodEyes.stop()

        let canceledNodEyes = EmotionPresentationController()
        canceledNodEyes.start()
        canceledNodEyes.presentListeningReaction(neutral)
        canceledNodEyes.presentListeningReaction(judgment(.idle, evidence: "", state: .unfinished)
            .listeningDecision(for: example))
        try await Task.sleep(for: .milliseconds(500))
        precondition(canceledNodEyes.listeningNodOffset == 0)
        precondition(canceledNodEyes.listeningReactionStatus.contains("문장 미완성"))
        canceledNodEyes.stop()

        let expiredEyes = EmotionPresentationController()
        expiredEyes.start(reducesMotion: true)
        var expiredNeutral = timedNeutral
        expiredNeutral.validUntil = ProcessInfo.processInfo.systemUptime - 1
        expiredEyes.presentListeningReaction(expiredNeutral)
        precondition(expiredEyes.listeningGazeWeight == 0 && expiredEyes.lastPresentedListeningRequestID == nil)
        precondition(expiredEyes.listeningReactionStatus.contains("유효 시간 만료"))
        expiredEyes.stop()

        let eyes = EmotionPresentationController()
        eyes.start(reducesMotion: true)
        var timedRelief = relief
        let observedAt = ProcessInfo.processInfo.systemUptime
        timedRelief.timing = ListeningFeedbackTiming(requestID: 55, recognizedAt: observedAt,
                                                    startedAt: observedAt, receivedAt: observedAt)
        eyes.presentListeningReaction(timedRelief)
        precondition(eyes.lastPresentedListeningRequestID == 55 && eyes.listeningEmotion == .happy)
        eyes.stop()

        let long = String(repeating: "가", count: 1000)
        let turns = (0..<8).map { EmotionContext.Turn(utterance: "\($0)" + long, petReaction: "idle") }
        let large = EmotionContext(requestID: 42, utterance: long, latestSegment: long,
                                   speechFinal: true, previousTurns: turns, currentPetEmotion: "idle")
        let bounded = try EmotionContext.decode(large.modelPrompt())
        precondition(bounded.requestID == 42 && bounded.utterance.count == 800)
        precondition(bounded.latestSegment?.count == 800 && bounded.previousTurns.count == 3)
        precondition(bounded.previousTurns.allSatisfy { $0.utterance.count == 140 })

        // 모델 입력만 압축한다. 현재 문장·정정 구간과 앱 내부 검사 문맥은 보존한다.
        let compactData = Data(try bounded.appleModelPrompt().utf8)
        let compact = try JSONSerialization.jsonObject(with: compactData) as! [String: Any]
        precondition(compact["utterance"] as? String == bounded.utterance)
        precondition(compact["latestSegment"] == nil, "동일한 현재 문장을 두 번 전송하지 않는다")
        precondition(compact["requestID"] == nil && compact["speechFinal"] == nil)
        precondition(compact["currentPetEmotion"] as? String == "idle")
        let compactTurns = compact["previousTurns"] as! [[String: Any]]
        precondition(compactTurns.count == 1)
        precondition(compactTurns[0]["utterance"] as? String == bounded.previousTurns.last?.utterance)
        let originalData = Data(try bounded.modelPrompt().utf8)
        precondition(compactData.count < originalData.count)
        precondition(bounded.previousTurns.count == 3 && bounded.latestSegment?.count == 800)

        let correction = EmotionContext(requestID: 43, utterance: "슬펐는데 지금은 괜찮아",
            latestSegment: "지금은 괜찮아", speechFinal: true,
            previousTurns: [EmotionContext.Turn(utterance: "발표를 망쳤어", petReaction: "disappointed")],
            currentPetEmotion: "disappointed")
        let correctionPayload = try JSONSerialization.jsonObject(with: Data(correction.appleModelPrompt().utf8)) as! [String: Any]
        precondition(correctionPayload["utterance"] as? String == correction.utterance)
        precondition(correctionPayload["latestSegment"] as? String == "지금은 괜찮아")
        precondition(judgment(.happy, evidence: "지금은 괜찮아").listeningDecision(for: correction).storyEmotion == .happy)
        precondition(judgment(.disappointed, evidence: "발표를 망쳤어").listeningDecision(for: correction).meaning == .uncertain)

        // AI 모드에서는 로컬 감정 규칙이 모델 결과보다 먼저 표정을 내면 안 됩니다.
        let waiting = WaitingContextReasoner()
        var reactions: [ListeningDecision] = []
        let controller = EmotionIntelligenceController(
            usesHandContext: false, usesListeningReactions: true,
            inferListening: { try await waiting.infer($0) },
            usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        controller.start(onEmotion: { _ in }, onListeningReaction: { reactions.append($0) })
        controller.receiveSpeech("너무 창피했어", at: ProcessInfo.processInfo.systemUptime,
                                 isFinal: false, utteranceID: 1)
        try await Task.sleep(for: .milliseconds(300))
        precondition(waiting.prompts.isEmpty, "Apple AI must wait for the quiet-boundary final, not a stable partial")
        let confirmedAt = ProcessInfo.processInfo.systemUptime
        controller.receiveSpeech("너무 창피했어", at: confirmedAt, utteranceID: 1,
            captureTiming: SpeechCaptureTiming(startedAt: confirmedAt - 2, endedAt: confirmedAt - 0.5))
        precondition(reactions.isEmpty)
        try await waitUntil { waiting.answers.count == 1 }
        let sent = try EmotionContext.decode(waiting.prompts[0])
        precondition(sent.utterance == "너무 창피했어" && sent.previousTurns.isEmpty)
        waiting.answer(judgment(.disappointed, evidence: "창피했어").listeningDecision(for: sent))
        try await waitUntil { reactions.count == 1 }
        precondition(reactions[0].storyEmotion == .disappointed)
        let capturedTiming = reactions[0].timing!
        precondition(capturedTiming.speechStartedAt == confirmedAt - 2)
        precondition(capturedTiming.speechEndedAt == confirmedAt - 0.5)
        precondition(capturedTiming.confirmedAt == confirmedAt && capturedTiming.speechEndToOutput! >= 0.5)
        precondition(controller.latestFeedbackTiming?.requestID == capturedTiming.requestID)
        precondition(controller.latestOutputDescription.contains("disappointed"))
        precondition(controller.diagnosticTraces.first?.feedbackTiming?.requestID == capturedTiming.requestID)
        controller.stop()
        precondition(controller.latestFeedbackTiming == nil)

        // 같은 발화 ID라도 뒤에 말이 추가됐으면 이전 문장의 응답은 적용하지 않습니다.
        reactions.removeAll()
        controller.start(onEmotion: { _ in }, onListeningReaction: { reactions.append($0) })
        controller.receiveSpeech("오늘 기뻤어", at: ProcessInfo.processInfo.systemUptime, utteranceID: 2)
        try await waitUntil { waiting.answers.count == 1 }
        controller.observeListeningTranscript("오늘 기뻤어 집에도 갔어", utteranceID: 2,
                                               at: ProcessInfo.processInfo.systemUptime)
        waiting.answer(judgment(.happy, evidence: "기뻤어").listeningDecision(for: input("오늘 기뻤어")))
        try await waitUntil { controller.diagnosticTraces.first?.finishedAt != nil }
        precondition(reactions.isEmpty)
        controller.stop()

        // 다음 판단은 앞의 확정 발화를 받습니다. 모델 보류도 표정 전달 단계까지 구분합니다.
        var contexts: [EmotionContext] = []
        let memory = EmotionIntelligenceController(
            usesHandContext: false, usesListeningReactions: true,
            inferListening: { prompt in
                let context = try EmotionContext.decode(prompt)
                contexts.append(context)
                return judgment(.idle, evidence: String(context.utterance.prefix(40)), state: .neutral)
                    .listeningDecision(for: context)
            }, usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        var neutralReactions: [ListeningDecision] = []
        memory.start(onEmotion: { _ in }, onListeningReaction: { neutralReactions.append($0) })
        memory.receiveSpeech("오늘 발표하다 말을 잊었어", at: ProcessInfo.processInfo.systemUptime, utteranceID: 10)
        try await waitUntil { memory.diagnosticTraces.first?.finishedAt != nil }
        precondition(neutralReactions.count == 1 && neutralReactions[0].validUntil != nil)
        precondition(memory.diagnosticTraces.first?.outcome?.contains("중립 경청") == true)
        memory.receiveSpeech("친구들이 괜찮다고 해줘서 지금은 마음이 놓였어", at: ProcessInfo.processInfo.systemUptime, utteranceID: 11)
        try await waitUntil { contexts.count == 2 }
        precondition(contexts[1].previousTurns.last?.utterance == "오늘 발표하다 말을 잊었어")
        memory.stop()

        // 로컬 모드에서는 주입한 모델 함수가 있어도 호출하지 않습니다.
        var calls = 0
        let local = EmotionIntelligenceController(
            usesHandContext: false, usesListeningReactions: true,
            inferListening: { _ in calls += 1; return relief },
            usesLocalFeelingRules: { true }, inferenceEnabled: { false })
        var localReactions: [ListeningDecision] = []
        local.start(onEmotion: { _ in }, onListeningReaction: { localReactions.append($0) })
        local.receiveSpeech("너무 창피했어", at: ProcessInfo.processInfo.systemUptime, utteranceID: 12)
        try await Task.sleep(for: .milliseconds(100))
        precondition(calls == 0 && localReactions.first?.storyEmotion == .disappointed)
        local.stop()
        print("PASS: bounded context, grounded output, neutral gaze/nod, cancellation/expiry, distinct deferral reasons, AI/local separation and conversation memory")
    }
}
