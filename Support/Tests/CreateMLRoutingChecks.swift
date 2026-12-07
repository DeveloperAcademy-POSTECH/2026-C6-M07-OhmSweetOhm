import Foundation

@main
struct CreateMLRoutingChecks {
    @MainActor static func main() async throws {
        for (label, expected) in SpeechLabelReactionMapper.emotions {
            var calls = 0
            var output: ListeningDecision?
            var sounds: [Emotion] = []
            let eyes = EmotionPresentationController()
            eyes.onEmotionVoiceRequested = { sounds.append($0) }
            eyes.start(reducesMotion: true)
            let controller = EmotionIntelligenceController(
                allowsSpeechPreviews: true,
                rechecksFinalSpeech: { true },
                usesHandContext: false, usesListeningReactions: true,
                inferListening: { prompt in
                    calls += 1
                    let input = try EmotionContext.decode(prompt)
                    return SpeechLabelReactionMapper.map(scores: [label: 0.95],
                        text: input.utterance, isFinal: input.speechFinal).decision
                }, usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
            controller.start(onEmotion: { _ in }, onListeningReaction: { decision in
                output = decision
                eyes.presentListeningReaction(decision)
            })
            let text = "오늘 나의 이야기를 들려줬어"
            controller.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime, isFinal: false, utteranceID: 1)
            for _ in 0..<200 {
                if output != nil { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            precondition(calls == 1 && output?.storyEmotion == expected, "Preview must react: \(label)")
            output = nil
            controller.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime, isFinal: true, utteranceID: 1)
            for _ in 0..<200 {
                if output != nil { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            precondition(calls == 2 && output?.storyEmotion == expected, label)
            precondition(eyes.listeningEmotion == expected, "Mapped expression must reach the eyes: \(label)")
            precondition(sounds.contains(expected), "The existing UT sound path must receive the mapped emotion: \(label)")
            controller.receiveSpeech(text, at: ProcessInfo.processInfo.systemUptime, isFinal: true, utteranceID: 1)
            try await Task.sleep(for: .milliseconds(80))
            precondition(calls == 2, "Repeated final result must not trigger twice")
            controller.stop()
            eyes.stop()
        }
        var outputs: [Emotion] = []
        var accepted: [Emotion] = []
        let controller = EmotionIntelligenceController(allowsSpeechPreviews: true,
            rechecksFinalSpeech: { true }, usesHandContext: false, usesListeningReactions: true,
            minimumListeningInterval: 0.01,
            inferListening: { prompt in
                let input = try EmotionContext.decode(prompt)
                return SpeechLabelReactionMapper.map(scores: ["기쁨": 0.99], text: input.utterance,
                    isFinal: input.speechFinal).decision
            }, usesLocalFeelingRules: { false }, requiresExactSpeechMatch: true)
        controller.start(onEmotion: { _ in }, onListeningReaction: { if let emotion = $0.storyEmotion { outputs.append(emotion) } })
        controller.onAcceptedStory = { _, emotion, _ in accepted.append(emotion) }
        controller.receiveVoiceActivity(true, utteranceID: 20)
        controller.receiveSpeech("오늘은 행복했지만 지금은 슬퍼", at: ProcessInfo.processInfo.systemUptime,
                                 isFinal: false, utteranceID: 20)
        for _ in 0..<200 {
            if !outputs.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(outputs.last == .happy && accepted.isEmpty)
        controller.receiveVoiceActivity(false, utteranceID: 20)
        controller.receiveSpeech("오늘은 행복했지만 지금은 슬퍼", at: ProcessInfo.processInfo.systemUptime,
                                 isFinal: true, utteranceID: 20)
        for _ in 0..<200 {
            if outputs.last == .disappointed { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(outputs.last == .disappointed && accepted == [.disappointed])
        controller.stop()
        print("PASS: six ML labels reach eyes and UT sound callback; previews, final rechecks and duplicate suppression")
    }
}
