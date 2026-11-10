import Foundation

@main struct AttachedObservationChecks {
    static func main() {
        var speechBuffer = SpeechUtteranceBuffer()
        let longSpeech = "중요한 첫 문장. " + String(repeating: "길게 들려준 이야기 ", count: 150) + "마지막 결론."
        precondition(speechBuffer.previewComplete(longSpeech) == longSpeech)
        precondition(speechBuffer.preview(longSpeech)?.count == 800)
        _ = speechBuffer.take(longSpeech)
        precondition(speechBuffer.previewComplete(longSpeech + " 다음 발화") == "다음 발화")
        var revisionBuffer = SpeechUtteranceBuffer()
        _ = revisionBuffer.take("나 오늘 집에 가서 밥 먹었어")
        precondition(revisionBuffer.previewComplete("나 오늘 집에 가서 밥 먹었어.") == nil)
        revisionBuffer.reset()
        _ = revisionBuffer.take("나 오늘 레이싱 게임 에서 꼴찌 해서 슬퍼")
        precondition(revisionBuffer.previewComplete("나 오늘 레이싱 게임에서 꼴찌 해서 슬퍼.") == nil)
        precondition(revisionBuffer.previewComplete("나 오늘 레이싱 게임에서 꼴찌 해서 슬퍼. 내일 다시 해볼래") == "내일 다시 해볼래")
        var punctuationOnly = AttachedObservationTranscript()
        punctuationOnly.record("밥 먹었어", isFinal: true, utteranceID: 1)
        punctuationOnly.record(".", isFinal: false, utteranceID: 2)
        precondition(punctuationOnly.draft().utterances.count == 1)
        precondition(!punctuationOnly.draft().hasUnfinishedSpeech)
        var transcript = AttachedObservationTranscript()
        precondition(transcript.draft().text.isEmpty)

        transcript.record("카페 가서", isFinal: false, utteranceID: 1)
        transcript.record("카페 가서 커피 마셨어", isFinal: false, utteranceID: 1)
        transcript.record("카페 가서 커피 마셨는데 맛있었어", isFinal: true, utteranceID: 1)
        // A delayed partial must not replace the final recognition.
        transcript.record("카페 가서", isFinal: false, utteranceID: 1)
        precondition(transcript.draft().text == "카페 가서 커피 마셨는데 맛있었어")
        precondition(!transcript.draft().hasUnfinishedSpeech)

        transcript.record("삼성이 이겨서 좋아", isFinal: false, utteranceID: 2)
        let endedWhileSpeaking = transcript.draft()
        precondition(endedWhileSpeaking.hasUnfinishedSpeech)
        precondition(endedWhileSpeaking.text == "카페 가서 커피 마셨는데 맛있었어\n삼성이 이겨서 좋아")
        transcript.record("삼성이 이겨서 좋아", isFinal: true, utteranceID: 2)
        transcript.record("삼성이 이겨서 좋아", isFinal: true, utteranceID: 2)
        precondition(!transcript.draft().hasUnfinishedSpeech)
        precondition(transcript.draft().text.components(separatedBy: "\n").count == 2)

        // Repeating the same sentence as a new turn is preserved.
        transcript.record("삼성이 이겨서 좋아", isFinal: true, utteranceID: 3)
        precondition(transcript.draft().text.components(separatedBy: "\n").count == 3)

        // A new visit contains no previous visit's speech.
        transcript = AttachedObservationTranscript()
        transcript.record("  ", isFinal: true, utteranceID: 1)
        precondition(transcript.draft().text.isEmpty)
        transcript.record(String(repeating: "가", count: 2100), isFinal: true, utteranceID: 2)
        precondition(transcript.draft().text.count == 2100)
        precondition(transcript.draft().text.hasPrefix(String(repeating: "가", count: 2100)))
        for id in UInt64(3)...70 {
            transcript.record("새 이야기 \(id)", isFinal: true, utteranceID: id)
        }
        precondition(transcript.draft().text.hasPrefix(String(repeating: "가", count: 2100)))
        precondition(transcript.draft().text.hasSuffix("새 이야기 70"))
        precondition(transcript.draft().utterances.count == 69)
        precondition(transcript.draft().storyText == transcript.draft().text, "Every unclassified turn must be available to the diary")
        transcript = AttachedObservationTranscript()
        transcript.record("손 해봐 손", isFinal: true, utteranceID: 1)
        precondition(!transcript.draft().hasInteractions)
        let hand = SeedEvent(eventID: "hand", evidence: "손 해봐 손", emotion: .happy,
                             occurredAt: .now, source: .offerHand)
        transcript.recordEvent(hand)
        transcript.recordEvent(hand)
        precondition(transcript.draft().events.count == 1)
        precondition(transcript.draft().hasInteractions)
        precondition(transcript.draft().storyText.isEmpty)

        // Early accepted emotion must be reviewed against the latest full
        // recognition, in either callback order, without replaying old partials.
        let early = SeedEvent(eventID: "session/speech/9", evidence: "한탄하고 싶어", emotion: .happy,
                              occurredAt: .now, source: .story, utterance: "한탄하고 싶어")
        let completed = "한탄하고 싶어 팀 때문에 짜증나 죽겠어"
        transcript.recordEvent(early)
        transcript.record(completed, isFinal: true, utteranceID: 9)
        transcript.record("한탄하고 싶어", isFinal: false, utteranceID: 9)
        precondition(transcript.draft().storyText == completed)
        precondition(transcript.draft().events.last?.emotion == .happy, "Diary review corrects mood separately")
        transcript = AttachedObservationTranscript()
        transcript.record(completed, isFinal: true, utteranceID: 9)
        transcript.recordEvent(early)
        transcript.recordEvent(early)
        precondition(transcript.draft().storyText == completed && transcript.draft().events.count == 1)
        print("Attached observation checks passed")
    }
}
