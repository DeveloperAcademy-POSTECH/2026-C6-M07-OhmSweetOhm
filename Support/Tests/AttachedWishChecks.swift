import Foundation

@main struct AttachedWishChecks {
    static func main() {
        precondition(AttachedWishProgress(wishID: nil) == nil)
        precondition(AttachedWishProgress(wishID: "fist") == nil)
        let cases: [(String, String, String, String)] = [
            ("wink", "'윙크'라고 말해보세요", "윙크하지 마", "윙크"),
            ("greeting", "양파카에게 인사해보세요", "하이킹을 했어", "안녕"),
            ("hand", "양파카에게 '손'이라고 해보세요", "손님이 왔어", "손"),
            ("goodNews", "양파카에게 좋았던 일을 얘기해주세요", "...", "오늘 친구를 만나서 좋았어")
        ]
        for (id, instruction, unrelated, speech) in cases {
            var progress = AttachedWishProgress(wishID: id)!
            precondition(progress.message == instruction)
            precondition(!progress.protectsCelebrationAudio)
            precondition(!progress.receiveSpeech(unrelated, isFinal: true))
            precondition(!progress.receiveSpeech(speech, isFinal: false), "Wait for committed speech")
            progress.finishCelebration()
            precondition(progress.step == .listening)
            precondition(progress.receiveSpeech(speech, isFinal: true))
            precondition(progress.message == "위시리스트를 달성했어요")
            precondition(!progress.receiveSpeech(speech, isFinal: true), "Only record completion once")
            progress.finishCelebration()
            precondition(progress.message == "우왓! 위시리스트를 달성했다!")
            precondition(progress.usesSubtitle)
            progress.finishCelebration()
            precondition(progress.message == "내가 노래불러줘야지!")
            precondition(progress.step == .singing && progress.usesSubtitle)
            precondition(progress.protectsCelebrationAudio)
            precondition(AttachedWishProgress.songResource == "YangpacaWishSong")
            progress.finishCelebration()
            precondition(progress.step == .singing, "A timer or failed start must never skip the song")
            progress.finishSongPlayback(completed: false)
            precondition(progress.step == .singing, "Interrupted or failed audio stays retryable")
            progress.finishSongPlayback(completed: true)
            precondition(progress.message == "아이폰을 탈착해보세요")
            precondition(!progress.usesSubtitle)
        }
        print("PASS: four wish prompts, matching committed speech, duplicate completion, and detachment guidance")
    }
}
