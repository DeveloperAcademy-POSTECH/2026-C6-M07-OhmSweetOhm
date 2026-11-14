import Foundation

@main struct AttachedWishChecks {
    static func main() {
        precondition(AttachedWishProgress(wishID: nil) == nil)
        precondition(AttachedWishProgress(wishID: "fist") == nil)
        let cases: [(String, String, String, String)] = [
            ("wink", "'윙크'라고 말해보세요", "윙크하지 마", "윙크"),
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
        var greeting = AttachedWishProgress(wishID: "greeting")!
        precondition(!greeting.receiveCarrot(), "Feeding cannot skip greeting and naming")
        precondition(!greeting.receiveSpeech("양파카", isFinal: true, faceDetected: true))
        precondition(greeting.greetingCompletedSteps == 0)
        precondition(!greeting.receiveSpeech("안녕", isFinal: false, faceDetected: true))
        precondition(!greeting.receiveSpeech("안녕", isFinal: true, faceDetected: false, utteranceID: 1))
        precondition(greeting.greetingCompletedSteps == 0, "A visible face is required for eye-contact greeting")
        precondition(!greeting.receiveSpeech("안녕", isFinal: true, faceDetected: true, utteranceID: 2))
        precondition(greeting.greetingCompletedSteps == 1 && greeting.step == .listening)
        precondition(!greeting.receiveSpeech("양파카", isFinal: true, utteranceID: 2))
        precondition(greeting.greetingCompletedSteps == 1, "One committed turn cannot complete two milestones")
        precondition(!greeting.receiveCarrot())
        precondition(!greeting.receiveSpeech("양파카는 귀여워", isFinal: true, utteranceID: 3))
        precondition(greeting.greetingCompletedSteps == 1)
        precondition(!greeting.receiveSpeech("양파카야", isFinal: true, utteranceID: 4))
        precondition(greeting.greetingCompletedSteps == 2 && greeting.awaitsCarrot)
        precondition(!greeting.receiveSpeech("당근 먹어", isFinal: true, utteranceID: 5))
        precondition(greeting.greetingCompletedSteps == 2, "Speech is not a feeding event")
        var resumed = AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: greeting.greetingCompletedSteps)!
        precondition(resumed.awaitsCarrot && resumed.receiveCarrot())
        precondition(resumed.greetingCompletedSteps == 3 && resumed.step == .achieved)
        precondition(!resumed.receiveCarrot(), "Duplicate hardware events must not reward twice")
        resumed.finishCelebration(); resumed.finishCelebration()
        resumed.finishSongPlayback(completed: true)
        precondition(resumed.step == .detach)
        var renamed = AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 1)!
        precondition(!renamed.receiveSpeech("초코야", isFinal: true, petName: "초코"))
        precondition(renamed.awaitsCarrot)
        precondition(AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 3)?.step == .achieved)
        print("PASS: ordered greeting/name/feeding milestones, face and final-speech gates, resume, duplicate rejection, and wish celebration")
    }
}
