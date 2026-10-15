import Foundation

@MainActor
private final class ScriptedReasoner {
    var requests: [(String, CheckedContinuation<OSOEmotion, Error>)] = []

    func infer(_ prompt: String) async throws -> OSOEmotion {
        try await withCheckedThrowingContinuation { requests.append((prompt, $0)) }
    }

    func reply(_ emotion: OSOEmotion) { requests.removeFirst().1.resume(returning: emotion) }
}

@main
struct EmotionIntelligenceChecks {
    @MainActor
    static func main() async throws {
        var buffer = OSOSpeechUtteranceBuffer()
        assert(buffer.take("안녕") == "안녕")

        var evolving = OSOSpeechUtteranceBuffer()
        assert(evolving.preview("너 정말 귀엽다") == "너 정말 귀엽다")
        assert(evolving.preview("너 정말 귀엽다고는 못 하겠어") == "너 정말 귀엽다고는 못 하겠어")
        assert(evolving.take("너 정말 귀엽다고는 못 하겠어") == "너 정말 귀엽다고는 못 하겠어")
        assert(evolving.preview("너 정말 귀엽다고는 못 하겠어") == nil)
        assert(evolving.preview("너 정말 귀엽다고는 못 하겠어 오늘은 못 놀아") == "오늘은 못 놀아")
        assert(buffer.take("안녕") == nil)
        assert(buffer.take("안녕 오늘은 못 놀아") == "오늘은 못 놀아")
        assert(buffer.take("안녕 오늘은 못 놀아") == nil)
        assert(buffer.take("안녕하세요 오늘은 같이 못 놀아") == "안녕하세요 오늘은 같이 못 놀아")
        buffer.reset()
        assert(buffer.take("안녕") == "안녕")
        assert(!OSOSpeechPhrasePolicy.canCommit("나는 너를 좋아한다고"))
        assert(!OSOSpeechPhrasePolicy.canCommit("그런데"))
        assert(OSOSpeechPhrasePolicy.canCommit("미안"))
        assert(OSOSpeechPhrasePolicy.canCommit("그거 하지 마"))
        assert(!OSOSpeechPhrasePolicy.canReactEarly("너 정말 귀엽다"))
        assert(OSOSpeechPhrasePolicy.canReactEarly("고마워!"))

        var memory = OSOEmotionConversation()
        for id in UInt64(1)...5 { memory.record(id: id, text: "발화 \(id)", at: Double(id)) }
        memory.noteReaction(.happy, for: 4)
        let previous = memory.previousTurns(excluding: 5, at: 6)
        assert(previous.map(\.utterance) == ["발화 2", "발화 3", "발화 4"])
        assert(previous.last?.petReaction == "happy")
        assert(memory.previousTurns(excluding: nil, at: 40).isEmpty)
        memory.reset()
        assert(memory.previousTurns(excluding: nil, at: 6).isEmpty)

        var gate = OSOEmotionDecisionGate()
        let old = gate.begin(at: 10)!
        let latest = gate.begin(at: 10.2)!
        assert(!gate.accept(.happy, ticket: old, at: 10.3))
        assert(gate.accept(.disappointed, ticket: latest, at: 10.4))
        let correction = gate.begin(at: 10.5)!
        assert(abs(gate.delayForDistinctReaction(.happy, ticket: correction, at: 10.5)! - 0.9) < 0.001)
        assert(gate.delayForDistinctReaction(.disappointed, ticket: correction, at: 10.5) == nil)
        let duplicate = gate.begin(at: 11.5)!
        assert(!gate.accept(.disappointed, ticket: duplicate, at: 11.6))
        let idle = gate.begin(at: 12)!
        assert(!gate.accept(.idle, ticket: idle, at: 12.1))
        let expired = gate.begin(at: 13)!
        assert(!gate.accept(.angry, ticket: expired, at: 16.1))
        let beforeImmediate = gate.begin(at: 17)!
        gate.protect(.angry, at: 17.1)
        assert(!gate.accept(.happy, ticket: beforeImmediate, at: 17.2))
        assert(gate.begin(at: 18) == nil)
        assert(gate.begin(at: 20) != nil)

        // The serial worker must discard an old answer and use the latest context.
        let reasoner = ScriptedReasoner()
        var outputs: [OSOEmotion] = []
        let controller = OSOEmotionIntelligenceController(infer: reasoner.infer, unavailableReason: { nil })
        controller.start { outputs.append($0) }
        controller.receiveGesture("hand waved left and right", at: uptime, interpret: false)
        controller.receiveSpeech("오랜만이야", at: uptime)
        try await settle()
        assert(reasoner.requests.count == 1)
        let json = try JSONSerialization.jsonObject(with: Data(reasoner.requests[0].0.utf8)) as! [String: Any]
        assert(json["utterance"] as? String == "오랜만이야")
        assert(json["hand"] as? String == "hand waved left and right")
        controller.receiveSpeech("오늘은 같이 못 놀아", at: uptime)
        assert(reasoner.requests.count == 1)
        reasoner.reply(.greeting)
        try await settle()
        assert(outputs.isEmpty && reasoner.requests.count == 1)
        reasoner.reply(.disappointed)
        try await settle()
        assert(outputs == [.disappointed])

        controller.stop()
        controller.start { outputs.append($0) }
        controller.receiveSpeech("너 정말 귀엽다", at: uptime, isFinal: false, utteranceID: 90)
        try await settle()
        reasoner.reply(.happy)
        try await settle()
        assert(outputs == [.disappointed])
        assert(controller.status.contains("문장 완성"))
        controller.receiveSpeech("너 정말 귀엽다", at: uptime, isFinal: true, utteranceID: 90)
        assert(outputs == [.disappointed, .happy])
        assert(reasoner.requests.isEmpty) // reuse preview result on confirmation
        controller.receiveSpeech("아니 나중에", at: uptime, utteranceID: 91)
        try await settle()
        let context = try JSONSerialization.jsonObject(with: Data(reasoner.requests[0].0.utf8)) as! [String: Any]
        let history = context["previousTurns"] as! [[String: Any]]
        assert(history.last?["utterance"] as? String == "너 정말 귀엽다")
        assert(history.last?["petReaction"] as? String == "happy")
        reasoner.reply(.disappointed)
        try await settle()
        assert(outputs == [.disappointed, .happy])
        try await Task.sleep(for: .milliseconds(1050))
        assert(outputs == [.disappointed, .happy, .disappointed])
        controller.stop()
        outputs = [.disappointed]

        // Any revised partial transcript invalidates an in-flight early guess,
        // before the replacement phrase has even stabilized enough to submit.
        controller.stop()
        controller.start { outputs.append($0) }
        controller.receiveSpeech("너 정말 귀엽다", at: uptime)
        try await settle()
        controller.invalidateSpeech()
        reasoner.reply(.happy)
        try await settle()
        assert(outputs == [.disappointed])
        controller.receiveSpeech("너 정말 귀엽다고는 못 하겠어", at: uptime)
        try await settle()
        assert(reasoner.requests.count == 1)
        reasoner.reply(.idle)
        try await settle()
        assert(outputs == [.disappointed])

        controller.stop()
        controller.start { outputs.append($0) }
        controller.receiveSpeech("귀엽다", at: uptime)
        try await settle()
        controller.protectImmediateEmotion(.angry, at: uptime)
        reasoner.reply(.happy)
        try await settle()
        assert(outputs == [.disappointed])
        controller.receiveSpeech("최고야", at: uptime)
        try await settle()
        assert(reasoner.requests.isEmpty)

        // Closing the screen invalidates an uncancellable in-flight result.
        controller.stop()
        controller.start { outputs.append($0) }
        controller.receiveSpeech("귀엽다", at: uptime)
        try await settle()
        controller.stop()
        reasoner.reply(.happy)
        try await settle()
        assert(outputs == [.disappointed])

        controller.start { outputs.append($0) }
        controller.receiveSpeech("귀엽다", at: uptime)
        try await Task.sleep(for: .milliseconds(3150))
        assert(controller.status.contains("지연"))
        reasoner.reply(.happy)
        try await settle()
        assert(outputs == [.disappointed])
        controller.stop()

        let unavailable = OSOEmotionIntelligenceController(
            infer: { _ in fatalError("Unavailable model must not be invoked") },
            unavailableReason: { "모델 미지원 · 기존 규칙 사용" }
        )
        unavailable.start { _ in fatalError("Unavailable model emitted an emotion") }
        unavailable.receiveSpeech("안녕", at: uptime)
        assert(unavailable.status.contains("미지원"))
        unavailable.stop()

        enum Failure: Error { case expected }
        let failing = OSOEmotionIntelligenceController(infer: { _ in throw Failure.expected }, unavailableReason: { nil })
        failing.start { _ in fatalError("Failed model emitted an emotion") }
        failing.receiveSpeech("안녕", at: uptime)
        try await settle()
        assert(failing.status.contains("기존 규칙"))
        failing.stop()

        let actual = OSOEmotionIntelligenceController()
        actual.start { _ in }
        print("Local model availability: \(actual.status)")
        actual.stop()
        print("PASS: early preview/context preservation, partial-revision cancellation, utterance deduplication, decision expiry, immediate-response priority, serial/latest-only inference, stop cancellation, timeout, unavailable model, and error fallback")
    }

    private static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static func settle() async throws { try await Task.sleep(for: .milliseconds(50)) }
}
