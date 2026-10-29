import Foundation

@main struct SpeechCompletionChecks {
    @MainActor static func main() async throws {
        let phrase = "카페가서 커피 마셨는데 커피 맛있었어"
        precondition(SpeechPhrasePolicy.canCommit(phrase))
        precondition(!SpeechPhrasePolicy.canCommit("카페가서 커피 마셨는데"))

        // 말이 끝났지만 VAD가 배경음을 음성으로 잡는 조건에서도 무기한 기다리지 않는다.
        var vad = VoiceActivityDetector()
        for frame in 0...100 { _ = vad.receive(decibels: -25, at: Double(frame) / 50) }
        for frame in 101...250 { _ = vad.receive(decibels: -46, at: Double(frame) / 50) }
        let afterSpeech = SpeechCompletionPolicy.state(lastTranscriptAt: 2, lastVoiceAt: vad.detectedSpeechEnd,
            isSpeaking: vad.isSpeaking, canCommit: true, at: 5)
        precondition(afterSpeech == .ready || afterSpeech == .transcriptFallback)

        func state(textAt: TimeInterval = 0, voiceAt: TimeInterval = 0, speaking: Bool = false,
                   complete: Bool = true, at time: TimeInterval) -> SpeechCompletionPolicy.State {
            SpeechCompletionPolicy.state(lastTranscriptAt: textAt, lastVoiceAt: voiceAt,
                isSpeaking: speaking, canCommit: complete, at: time)
        }
        precondition(state(at: 0.49) == .waitingForTranscript)
        precondition(state(at: 0.5) == .ready)
        precondition(state(voiceAt: 0.8, speaking: true, at: 0.9) == .waitingForVoice)
        precondition(state(voiceAt: 1.5, speaking: true, at: 1.5) == .transcriptFallback)
        precondition(state(textAt: 1.4, voiceAt: 1.5, speaking: true, at: 1.5) == .waitingForTranscript)
        precondition(state(textAt: 1.4, voiceAt: 2.91, speaking: true, at: 2.91) == .transcriptFallback)
        precondition(state(voiceAt: 30, speaking: true, complete: false, at: 30) == .waitingForVoice)

        // 긴 누적 전사가 완성된 뒤에도, 전체 문장이 한 번만 모델에 도달해야 한다.
        var prompts: [EmotionContext] = []
        var decisions: [ListeningDecision] = []
        let brain = EmotionIntelligenceController(usesHandContext: false, usesListeningReactions: true,
            minimumListeningInterval: 0, inferListening: { prompt in
                let context = try EmotionContext.decode(prompt)
                prompts.append(context)
                return ContextEmotionJudgment(state: .story, emotion: .happy,
                    evidence: "커피 맛있었어", explanation: "").listeningDecision(for: context)
            }, usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        brain.start(onEmotion: { _ in }, onListeningReaction: { decisions.append($0) })
        brain.receiveVoiceActivity(true, utteranceID: 17)
        for text in ["카페가서", "카페가서 커피 마셨는데", phrase] {
            brain.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime, isFinal: false, utteranceID: 17)
        }
        try await Task.sleep(for: .milliseconds(550))
        precondition(prompts.isEmpty)
        brain.receiveVoiceActivity(false, utteranceID: 17)
        brain.receiveSpeech(phrase, at: ProcessInfo.processInfo.systemUptime, isFinal: true, utteranceID: 17)
        for _ in 0..<100 {
            if !decisions.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(prompts.count == 1 && prompts[0].utterance == phrase && prompts[0].speechFinal)
        precondition(decisions.count == 1 && decisions[0].storyEmotion == .happy)
        precondition(brain.latestOutputDescription.contains("happy"))
        brain.stop()
        print("PASS: 0.5s quiet boundary, bounded VAD wait, continuation reset, unfinished protection and full coffee-story inference")
    }
}
