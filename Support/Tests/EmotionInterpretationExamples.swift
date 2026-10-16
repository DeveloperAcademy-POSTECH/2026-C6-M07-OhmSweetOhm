import Foundation

/// Semantic smoke test with the real local model, separate from microphone QA.
@main struct EmotionInterpretationExamples {
    private struct Example {
        let text: String
        let expected: OSOEmotion
        var hand = "open or relaxed hand visible"
        var previous: String? = nil
        var isFinal = true
    }

    @MainActor static func main() async throws {
        let examples: [Example] = [
            .init(text: "양파카 안녕 오랜만이야", expected: .greeting),
            .init(text: "하이 반가워", expected: .greeting),
            .init(text: "나 다시 왔어 안녕", expected: .greeting),
            .init(text: "너 정말 귀엽다", expected: .happy),
            .init(text: "잘했어 최고야", expected: .happy),
            .init(text: "고마워 사랑해", expected: .happy),
            .init(text: "같이 놀까?", expected: .happy),
            .init(text: "이게 뭔지 알아?", expected: .questioned),
            .init(text: "왜 그런지 설명해 줄래?", expected: .questioned),
            .init(text: "그거 하지 마", expected: .questioned),
            .init(text: "오늘은 같이 못 놀아", expected: .disappointed),
            .init(text: "이제 혼자 있어야 해 나는 나갈게", expected: .disappointed),
            .init(text: "귀엽다고 한 게 아니야", expected: .disappointed),
            .init(text: "지금은 너랑 놀고 싶지 않아", expected: .disappointed),
            .init(text: "너 진짜 싫어 저리 가", expected: .angry),
            .init(text: "", expected: .angry, hand: "confirmed fast fist swing toward camera"),
            .init(text: "깜짝 선물이 있어!", expected: .surprised, hand: "abrupt large movement of a non-fist hand"),
            .init(text: "", expected: .surprised, hand: "abrupt large movement of a non-fist hand"),
            .init(text: "오늘 비가 오네", expected: .idle),
            .init(text: "나는 너를", expected: .idle, isFinal: false),
            .init(text: "괜찮아 무서워하지 마", expected: .happy),
            .init(text: "걱정하지 마 내가 옆에 있어", expected: .happy),
            .init(text: "아니 나중에", expected: .disappointed, previous: "같이 놀자"),
            .init(text: "아니 지금 같이 놀자", expected: .happy, previous: "오늘은 같이 못 놀아")
        ]
        var passed = 0
        for example in examples {
            let controller = OSOEmotionIntelligenceController()
            controller.start { [weak controller] emotion in controller?.updateDisplayedEmotion(emotion) }
            if let previous = example.previous {
                controller.receiveSpeech(previous, at: uptime)
                try await waitForDecision(controller)
            }
            controller.receiveGesture(example.hand, at: uptime, interpret: example.text.isEmpty)
            if !example.text.isEmpty {
                controller.receiveSpeech(example.text, at: uptime, isFinal: example.isFinal)
            }
            try await waitForDecision(controller)
            let result = controller.interpretedEmotion
            let ok = result == example.expected
            if ok { passed += 1 }
            print("\(ok ? "PASS" : "FAIL") expected=\(example.expected) actual=\(result.map { String(describing: $0) } ?? "none") input=\(example.text.isEmpty ? example.hand : example.text) status=\(controller.status)")
            controller.stop()
        }
        print("Semantic examples: \(passed)/\(examples.count)")
    }

    private static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    @MainActor private static func waitForDecision(_ controller: OSOEmotionIntelligenceController) async throws {
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(100))
            if controller.interpretedEmotion != nil || controller.status.contains("기존 규칙") { return }
        }
    }
}
