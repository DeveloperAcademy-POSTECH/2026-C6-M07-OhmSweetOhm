import Foundation

@main
struct LocalEmotionChecks {
    @MainActor static func main() async throws {
        var emotions: [Emotion] = []
        var reactions: [ListeningDecision] = []
        let controller = EmotionIntelligenceController(
            usesHandContext: false, usesListeningReactions: true)
        controller.start(onEmotion: { emotions.append($0) },
                         onListeningReaction: { reactions.append($0) })
        var now = ProcessInfo.processInfo.systemUptime
        controller.receiveSpeech("안녕하세요", at: now, isFinal: false, utteranceID: 1)
        controller.receiveSpeech("안녕하세요", at: now, utteranceID: 1)
        precondition(emotions == [.greeting], "greetings react once without an API")
        controller.receiveSpeech("궁디팡팡", at: now, utteranceID: 2)
        precondition(emotions == [.greeting, .happy], "affection remains local")
        controller.stop()

        controller.start(onEmotion: { emotions.append($0) },
                         onListeningReaction: { reactions.append($0) })
        now = ProcessInfo.processInfo.systemUptime
        controller.receiveSpeech("너무 창피했어", at: now, utteranceID: 3)
        precondition(reactions.last?.storyEmotion == .disappointed, "explicit feelings remain local")
        controller.receiveSpeech("오늘은 도서관에서 책을 읽었어", at: now, utteranceID: 4)
        try await Task.sleep(for: .milliseconds(250))
        precondition(controller.diagnosticTraces.isEmpty, "production must never enqueue inference")
        precondition(!controller.isAwaitingReaction, "ordinary speech must not wait for a removed API")
        controller.stop()
        print("PASS: production local greeting, affection and story feelings; no inference queue")
    }
}
