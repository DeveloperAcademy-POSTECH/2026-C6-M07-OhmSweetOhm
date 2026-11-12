import Foundation

@main struct CompanionReplyChecks {
    @MainActor static func main() async throws {
        var replies: [CompanionReplyController.Reply] = []
        var histories: [[String]] = []
        let controller = CompanionReplyController(silenceDuration: 0.2, minimumInterval: 0.5, prepareDelay: 0.01) { _, history in
            histories.append(history)
            return "나도 궁금해."
        }
        controller.onReply = { reply in replies.append(reply); controller.show(reply); return true }
        controller.start()
        controller.observeVoice(true)
        controller.observeTranscript("오늘 영상 봤어", isFinal: true, id: 1)
        try await Task.sleep(for: .milliseconds(250))
        precondition(replies.isEmpty, "Never answer while speech is active")
        controller.observeVoice(false)
        try await Task.sleep(for: .milliseconds(100))
        precondition(replies.isEmpty, "Wait for silence")
        controller.observeVoice(true)
        try await Task.sleep(for: .milliseconds(150))
        precondition(replies.isEmpty, "New speech cancels the pending answer")
        controller.observeTranscript("오늘 영상을 봤어", isFinal: true, id: 1)
        controller.observeVoice(false)
        try await Task.sleep(for: .milliseconds(260))
        precondition(replies.count == 1 && controller.subtitle == "나도 궁금해.")
        controller.observeTranscript("오늘 영상을 봤었어", isFinal: true, id: 1)
        precondition(controller.subtitle == nil, "A changed transcript must not leave a stale subtitle")
        controller.observeVoice(true)
        controller.observeTranscript("또 보고 싶어", isFinal: true, id: 2)
        controller.observeVoice(false)
        try await Task.sleep(for: .milliseconds(260))
        precondition(replies.count == 1, "Do not answer every turn")
        try await Task.sleep(for: .milliseconds(300))
        controller.observeVoice(true)
        controller.observeTranscript("정말 재밌었어", isFinal: true, id: 3)
        controller.observeVoice(false)
        try await Task.sleep(for: .milliseconds(260))
        precondition(replies.count == 2 && histories.last?.contains("또 보고 싶어") == true)
        controller.stop()
        controller.observeTranscript("종료 후", isFinal: true, id: 4)
        try await Task.sleep(for: .milliseconds(250))
        precondition(replies.count == 2 && controller.subtitle == nil)
        precondition(CompanionReplyController.shortReply("하나.\n둘.", source: "다름") == nil)
        precondition(CompanionReplyController.shortReply(String(repeating: "가", count: 25), source: "다름") == nil)
        var attempts = 0
        var replayed: CompanionReplyController.Reply?
        let busy = CompanionReplyController(silenceDuration: 0.1, minimumInterval: 0, prepareDelay: 0) { _, _ in "그랬구나." }
        busy.onReply = { reply in
            attempts += 1
            if attempts < 3 { return false }
            replayed = reply
            return true
        }
        busy.start()
        busy.observeVoice(true)
        busy.observeTranscript("오늘 산책했어", isFinal: true, id: 10)
        busy.observeVoice(false)
        try await Task.sleep(for: .milliseconds(650))
        precondition(attempts == 3 && replayed?.text == "그랬구나.", "Retry after another short sound finishes")
        busy.stop()
        print("PASS: silence, interruption, cooldown, short subtitle, context, busy retry and stop")
    }
}
