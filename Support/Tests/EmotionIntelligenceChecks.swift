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

        // Explicit affection reacts locally, even when Gemini is unavailable.
        assert(OSOSpeechPhrasePolicy.immediateEmotion("궁디팡팡") == .happy)
        assert(OSOSpeechPhrasePolicy.immediateEmotion("궁디 팡 팡!") == .happy)
        assert(OSOSpeechPhrasePolicy.immediateEmotion("자, 궁디팡팡 해줄게") == .happy)
        assert(OSOSpeechPhrasePolicy.immediateEmotion("궁디팡") == nil)
        var keywordOutputs: [OSOEmotion] = []
        let keyword = OSOEmotionIntelligenceController(
            infer: { _ in fatalError("Local keyword must not call Gemini") },
            unavailableReason: { "offline" }
        )
        keyword.start { keywordOutputs.append($0) }
        keyword.receiveSpeech("궁디 팡팡", at: uptime, isFinal: false, utteranceID: 1)
        assert(keywordOutputs == [.happy] && keyword.interpretedEmotion == .happy)
        assert(!keyword.isAwaitingReaction)
        keyword.receiveSpeech("궁디팡팡!", at: uptime, isFinal: false, utteranceID: 1)
        keyword.receiveSpeech("궁디팡팡 해줄게", at: uptime, utteranceID: 1)
        assert(keywordOutputs == [.happy], "Partial/final callbacks must not replay the expression")
        keyword.receiveSpeech("궁디팡팡", at: uptime, utteranceID: 2)
        assert(keywordOutputs == [.happy, .happy], "A new utterance can react again")
        keyword.stop()
        keyword.receiveSpeech("궁디팡팡", at: uptime, utteranceID: 3)
        assert(keywordOutputs.count == 2)
        keyword.start { keywordOutputs.append($0) }
        keyword.receiveSpeech("궁디팡팡", at: uptime, utteranceID: 1)
        assert(keywordOutputs.count == 3, "Restart must clear keyword deduplication")
        keyword.stop()

        var memory = OSOEmotionConversation()
        for id in UInt64(1)...5 { memory.record(id: id, text: "발화 \(id)", at: Double(id)) }
        memory.noteReaction(.happy, for: 4)
        let previous = memory.previousTurns(excluding: 5, at: 6)
        assert(previous.map(\.utterance) == ["발화 2", "발화 3", "발화 4"])
        assert(previous.last?.petReaction == "happy")
        assert(memory.previousTurns(excluding: nil, at: 40).isEmpty)
        memory.reset()
        assert(memory.previousTurns(excluding: nil, at: 6).isEmpty)

        // Production must not burn requests on evolving recognizer partials.
        let confirmedReasoner = ScriptedReasoner()
        var confirmedOutputs: [OSOEmotion] = []
        let confirmed = OSOEmotionIntelligenceController(infer: confirmedReasoner.infer, unavailableReason: { nil })
        confirmed.start { confirmedOutputs.append($0) }
        for text in ["너", "너 정말", "너 정말 귀엽", "너 정말 귀엽다"] {
            confirmed.invalidateSpeech()
            confirmed.receiveSpeech(text, at: uptime, isFinal: false, utteranceID: 1)
            confirmed.receiveGesture("ordinary hand wave", at: uptime)
            try await settle()
            assert(confirmedReasoner.requests.isEmpty, "Partials must not submit directly or through a hand event")
            assert(confirmed.diagnosticTraces.isEmpty)
        }
        confirmed.receiveSpeech("너 정말 귀엽다", at: uptime, utteranceID: 1)
        try await settle()
        assert(confirmedReasoner.requests.count == 1)
        assert(confirmed.diagnosticTraces.first?.input == "발화 확정")
        let confirmedJSON = try JSONSerialization.jsonObject(with: Data(confirmedReasoner.requests[0].0.utf8)) as! [String: Any]
        assert(confirmedJSON["speechFinal"] as? Bool == true)
        assert(confirmedJSON["hand"] as? String == "ordinary hand wave")
        confirmed.receiveSpeech("너 정말 귀엽다", at: uptime, utteranceID: 1)
        try await settle()
        assert(confirmedReasoner.requests.count == 1 && confirmed.diagnosticTraces.count == 1)
        confirmedReasoner.reply(.happy)
        try await settle()
        assert(confirmedOutputs == [.happy])
        confirmed.receiveSpeech("너 정말 귀엽다", at: uptime, utteranceID: 1)
        try await settle()
        assert(confirmedReasoner.requests.isEmpty && confirmed.diagnosticTraces.count == 1,
               "Repeated final callbacks after completion cannot submit again")
        confirmed.receiveSpeech("오늘은 같이 못 놀아", at: uptime, utteranceID: 2)
        try await settle()
        assert(confirmedReasoner.requests.count == 1)
        confirmed.invalidateSpeech()
        confirmed.receiveSpeech("아니", at: uptime, isFinal: false, utteranceID: 3)
        confirmedReasoner.reply(.angry)
        try await settle()
        assert(confirmedOutputs == [.happy], "A final-only pipeline must still reject superseded answers")
        confirmed.receiveSpeech("궁디 팡팡", at: uptime, isFinal: false, utteranceID: 3)
        assert(confirmedOutputs == [.happy, .happy], "Explicit local keywords must stay immediate")
        assert(confirmedReasoner.requests.isEmpty)
        confirmed.stop()

        // Acoustic onset cancels the previous answer before a new transcript exists.
        let interruptedReasoner = ScriptedReasoner()
        var interruptedOutputs: [OSOEmotion] = []
        let interrupted = OSOEmotionIntelligenceController(infer: interruptedReasoner.infer, unavailableReason: { nil })
        interrupted.start { interruptedOutputs.append($0) }
        interrupted.receiveSpeech("지난 말", at: uptime, utteranceID: 1)
        try await settle()
        interrupted.receiveVoiceActivity(true, utteranceID: 2)
        assert(interrupted.conversationState == .listening)
        interrupted.receiveGesture("hand wave before transcription", at: uptime)
        interruptedReasoner.reply(.happy)
        try await settle()
        assert(interruptedOutputs.isEmpty, "Speech onset alone must reject the previous answer")
        assert(interruptedReasoner.requests.isEmpty, "A hand event must not submit old speech during acoustic listening")
        interrupted.receiveVoiceActivity(false, utteranceID: 2)
        assert(interrupted.conversationState == .receiving)
        interrupted.receiveSpeech("오늘 좋았는데", at: uptime, isFinal: false, utteranceID: 2)
        try await settle()
        assert(interruptedReasoner.requests.isEmpty)
        interrupted.receiveSpeech("오늘 좋았는데 사실은 힘들었어", at: uptime, utteranceID: 2)
        try await settle()
        interruptedReasoner.reply(.disappointed)
        try await settle()
        assert(interruptedOutputs == [.disappointed])
        interrupted.updateDisplayedEmotion(.disappointed)
        assert(interrupted.interactionEvents.contains { $0.contains("실제 표정 표시") })
        assert(!interrupted.diagnosticReport.contains("사실은 힘들었어"))
        interrupted.stop()

        // New speech also cancels an answer held by the expression rate limit.
        var deferredOutputs: [OSOEmotion] = []
        var deferredCalls = 0
        let deferred = OSOEmotionIntelligenceController(infer: { _ in
            deferredCalls += 1
            return deferredCalls == 1 ? .happy : .disappointed
        }, unavailableReason: { nil })
        deferred.start { deferredOutputs.append($0) }
        deferred.receiveSpeech("첫 문장", at: uptime, utteranceID: 1)
        try await settle()
        deferred.receiveSpeech("둘째 문장", at: uptime, utteranceID: 2)
        try await settle()
        assert(deferred.diagnosticTraces.first?.phase == .expression)
        deferred.receiveVoiceActivity(true, utteranceID: 3)
        try await Task.sleep(for: .milliseconds(1050))
        assert(deferredOutputs == [.happy], "A deferred emotion must not interrupt the next utterance")
        deferred.stop()

        var productionGate = OSOEmotionDecisionGate()
        let productionTicket = productionGate.begin(at: 0)!
        assert(productionTicket.deadline == 8)
        assert(productionGate.isCurrent(productionTicket, at: 3.5))
        assert(!productionGate.isCurrent(productionTicket, at: 8.01))
        productionGate.invalidate()
        assert(!productionGate.isCurrent(productionTicket, at: 3.6))
        var slowOutputs: [OSOEmotion] = []
        let slow = OSOEmotionIntelligenceController(infer: { _ in
            try await Task.sleep(for: .milliseconds(3250))
            return .happy
        }, unavailableReason: { nil })
        slow.start { slowOutputs.append($0) }
        slow.receiveSpeech("완성된 다정한 말", at: uptime)
        try await Task.sleep(for: .milliseconds(3500))
        assert(slowOutputs == [.happy], "Current answers after three seconds must now apply")
        assert(slow.diagnosticBudget.contains("8초"))
        assert(slow.diagnosticTraces.first?.outcome?.contains("표정 전환 요청") == true)
        slow.stop()

        var gate = OSOEmotionDecisionGate(lifetime: 3)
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
        let controller = OSOEmotionIntelligenceController(infer: reasoner.infer, unavailableReason: { nil }, decisionLifetime: 3, allowsSpeechPreviews: true)
        controller.start { outputs.append($0) }
        controller.receiveSpeech("완성된 인사", at: uptime, isFinal: false, utteranceID: 89)
        try await settle()
        controller.receiveSpeech("완성된 인사", at: uptime, utteranceID: 89)
        assert(reasoner.requests.count == 1, "Final confirmation must reuse its pending inference")
        assert(controller.diagnosticTraces.first?.events.contains(where: { $0.contains("진행 중인 미리보기 요청 재사용") }) == true)
        reasoner.reply(.idle)
        try await settle()
        controller.stop()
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
        assert(controller.diagnosticTraces.first?.events.contains(where: { $0.contains("수신된 AI 판단 재사용") }) == true)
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
        assert(controller.status.contains("통신 대기 중 판단 기한"))
        assert(controller.diagnosticTraces.first?.outcome?.contains("통신 대기") == true)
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

        // Distinct utterances with the same visible emotion use the small cue;
        // confirming an early result must not repeat it or emit another command.
        var acknowledgements: [OSOEmotion] = []
        let repeating = OSOEmotionIntelligenceController(infer: { _ in .happy }, unavailableReason: { nil }, allowsSpeechPreviews: true)
        repeating.start(onEmotion: { _ in fatalError("Visible happy must not replay") },
                        currentEmotion: .happy, onAcknowledgement: { acknowledgements.append($0) })
        repeating.receiveSpeech("고마워", at: uptime, isFinal: false, utteranceID: 101)
        try await settle()
        assert(acknowledgements == [.happy] && !repeating.isAwaitingReaction)
        repeating.receiveSpeech("고마워", at: uptime, isFinal: true, utteranceID: 101)
        try await settle()
        assert(acknowledgements == [.happy])
        try await Task.sleep(for: .milliseconds(1050))
        repeating.receiveSpeech("사랑해", at: uptime, utteranceID: 102)
        try await settle()
        assert(acknowledgements == [.happy, .happy])
        repeating.protectImmediateEmotion(.angry, at: uptime)
        repeating.receiveSpeech("잘했어", at: uptime, utteranceID: 103)
        try await settle()
        assert(acknowledgements.count == 2 && !repeating.isAwaitingReaction)
        repeating.stop()

        enum Failure: Error { case expected }
        let failing = OSOEmotionIntelligenceController(infer: { _ in throw Failure.expected }, unavailableReason: { nil })
        failing.start { _ in fatalError("Failed model emitted an emotion") }
        failing.receiveSpeech("안녕", at: uptime)
        try await settle()
        assert(failing.status.contains("기존 규칙"))
        failing.stop()

        // A received answer waiting for speech completion is not network latency.
        let held = OSOEmotionIntelligenceController(infer: { _ in .happy }, unavailableReason: { nil }, decisionLifetime: 3, allowsSpeechPreviews: true)
        held.start { _ in fatalError("Unconfirmed phrase must not emit an emotion") }
        held.receiveSpeech("진단에 포함하면 안 되는 원문", at: uptime, isFinal: false, utteranceID: 1)
        try await settle()
        assert(held.diagnosticTraces.first?.phase == .speech)
        assert(held.diagnosticTraces.first?.events.contains(where: { $0.contains("수신 완료") }) == true)
        try await Task.sleep(for: .milliseconds(3050))
        // Timer coalescing under build load may wake the test before the deadline task.
        for _ in 0 ..< 30 {
            if held.diagnosticTraces.first?.finishedAt != nil { break }
            try await settle()
        }
        assert(held.status.contains("발화 확정 대기 만료"))
        assert(!held.status.contains("통신 대기"))
        assert(held.diagnosticTraces.first?.duration(.speech, at: uptime) ?? 0 > 2.8)
        assert(!held.diagnosticReport.contains("진단에 포함하면 안 되는 원문"))
        held.stop()
        let priorID = held.diagnosticTraces.first!.id
        held.start { _ in }
        held.receiveSpeech("또 다른 입력", at: uptime, isFinal: false, utteranceID: 1)
        try await settle()
        assert(held.diagnosticTraces.first!.id > priorID)
        held.invalidateSpeech()
        assert(held.diagnosticTraces.first?.outcome?.contains("음성 인식 내용 변경") == true)
        assert(held.diagnosticTraces.dropFirst().first?.outcome?.contains("발화 확정 대기 만료") == true)
        held.stop()

        // Pending work accumulates queue time rather than being called server delay.
        let queuedReasoner = ScriptedReasoner()
        let queued = OSOEmotionIntelligenceController(infer: queuedReasoner.infer, unavailableReason: { nil })
        queued.start { _ in }
        queued.receiveSpeech("첫 입력", at: uptime)
        try await settle()
        queued.receiveSpeech("다음 입력", at: uptime)
        try await settle()
        assert(queued.diagnosticTraces.first?.phase == .queued)
        assert(queued.diagnosticTraces[1].outcome?.contains("새 상황") == true)
        queuedReasoner.reply(.idle)
        try await settle()
        assert(queued.diagnosticTraces.first?.duration(.queued, at: uptime) ?? 0 >= 0.04)
        queuedReasoner.reply(.idle)
        try await settle()
        assert(queued.diagnosticTraces.first?.outcome?.contains("idle 판단") == true)
        queued.stop()

        let offline = OSOEmotionIntelligenceController(infer: { _ in throw URLError(.notConnectedToInternet) }, unavailableReason: { nil })
        offline.start { _ in }
        offline.receiveSpeech("연결 점검", at: uptime)
        try await settle()
        assert(offline.status.contains("-1009"))
        assert(offline.diagnosticTraces.first?.outcome?.contains("인터넷 연결 없음") == true)
        offline.stop()
        offline.start { _ in }
        for id in UInt64(1) ... 15 {
            offline.receiveSpeech("이 원문은 진단 복사에 포함되지 않아야 함", at: uptime, utteranceID: id)
        }
        assert(offline.diagnosticTraces.count == 12)
        assert(Set(offline.diagnosticTraces.map(\.id)).count == 12)
        assert(!offline.diagnosticReport.contains("이 원문은"))
        offline.stop()

        var timing = OSOEmotionDiagnosticTrace(id: 1, input: "발화 확정", at: 10)
        timing.record("시작", phase: .throttle, at: 10.2)
        timing.record("전송", phase: .transport, at: 11.0)
        timing.record("수신", phase: .speech, at: 11.5)
        timing.finish("확정", at: 12)
        assert(abs(timing.duration(.queued, at: 20) - 0.2) < 0.001)
        assert(abs(timing.duration(.throttle, at: 20) - 0.8) < 0.001)
        assert(abs(timing.duration(.transport, at: 20) - 0.5) < 0.001)
        assert(abs(timing.duration(.speech, at: 20) - 0.5) < 0.001)
        timing.record("늦은 이벤트", phase: .transport, at: 20)
        assert(timing.outcome == "확정" && timing.events.count == 5)

        var canceledSpeech = OSOEmotionDiagnosticTrace(id: 20, input: "발화 미리보기", at: 0)
        canceledSpeech.transportError = -999
        canceledSpeech.finish("음성 인식 내용 변경 · 이전 판단 취소", at: 0.03)
        assert(canceledSpeech.terminalTransportDescription!.contains("음성 인식 수정"))
        var canceledDeadline = OSOEmotionDiagnosticTrace(id: 21, input: "발화 미리보기", at: 0)
        canceledDeadline.transportError = -999
        canceledDeadline.finish("판단 기한 8초 만료", at: 8)
        assert(canceledDeadline.terminalTransportDescription!.contains("판단 기한 만료"))
        canceledDeadline.transportError = -1001
        assert(canceledDeadline.terminalTransportDescription!.contains("통신 시간 초과"))

        let actual = OSOEmotionIntelligenceController()
        actual.start { _ in }
        print("Gemini configuration: \(actual.status)")
        actual.stop()
        print("PASS: production final-only speech, gesture coalescing, duplicate-final suppression, compact-request compatibility, request diagnostics (queue, deadline, speech-wait expiry, offline code, bounded metadata history, privacy, stage timing), early preview/context preservation, partial-revision cancellation, utterance deduplication, decision expiry, immediate-response priority, serial/latest-only inference, stop cancellation, timeout, unavailable model, and error fallback")
    }

    private static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static func settle() async throws { try await Task.sleep(for: .milliseconds(50)) }
}
