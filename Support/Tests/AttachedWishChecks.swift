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
        let greetingGuideID = greeting.guideID
        precondition(!greeting.receivePhotoCaptured(), "A photo cannot skip the greeting")
        precondition(!greeting.receiveNameCall(utteranceID: 1), "Naming cannot skip greeting and photo")
        precondition(!greeting.receiveSpeech("양파카", isFinal: true, faceDetected: true))
        precondition(greeting.greetingCompletedSteps == 0)
        precondition(!greeting.receiveSpeech("안녕", isFinal: false, faceDetected: true))
        precondition(!greeting.receiveSpeech("안녕", isFinal: true, faceDetected: false, utteranceID: 1))
        precondition(greeting.greetingCompletedSteps == 0, "A visible face is required for eye-contact greeting")
        precondition(!greeting.receiveSpeech("안녕", isFinal: true, faceDetected: true, utteranceID: 2))
        precondition(greeting.greetingCompletedSteps == 1 && greeting.awaitsPhoto)
        precondition(greeting.message == "양파카와 함께 사진을 찍어보세요")
        precondition(greeting.guideID != greetingGuideID, "Each milestone restarts its own toast")
        let photoGuideID = greeting.guideID
        precondition(!greeting.receiveNameCall(utteranceID: 3), "Names cannot replace a camera capture")
        precondition(!greeting.receiveSpeech("양파카", isFinal: true, utteranceID: 3))
        precondition(greeting.awaitsPhoto)
        var resumedPhoto = AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 1)!
        precondition(resumedPhoto.awaitsPhoto && resumedPhoto.receivePhotoCaptured())
        precondition(resumedPhoto.awaitsNameCall && !resumedPhoto.receivePhotoCaptured(), "Capture callbacks are idempotent")
        precondition(greeting.receivePhotoCaptured())
        precondition(greeting.greetingCompletedSteps == 2 && greeting.awaitsNameCall)
        precondition(greeting.message == "양파카의 이름을 불러주세요" && greeting.guideID != photoGuideID)
        precondition(!greeting.receiveSpeech("양파카는 귀여워", isFinal: true, utteranceID: 4))
        precondition(greeting.greetingCompletedSteps == 2)
        precondition(greeting.receiveNameCall(utteranceID: 5), "A validated live name completes the final milestone")
        precondition(greeting.greetingCompletedSteps == 3 && greeting.step == .achieved)
        precondition(!greeting.receiveNameCall(utteranceID: 5) && !greeting.receivePhotoCaptured())
        precondition(greeting.message == "위시리스트를 달성했어요" && greeting.celebrationDelay == 5)
        greeting.finishCelebration()
        precondition(greeting.message == "우왓! 위시리스트를 달성했다!" && greeting.celebrationDelay == 2)
        greeting.finishCelebration()
        precondition(greeting.message == "내가 노래 불러줘야지" && greeting.step == .singing)
        greeting.finishSongPlayback(completed: false)
        precondition(greeting.step == .singing, "A failed song cannot show the detachment instruction")
        greeting.finishSongPlayback(completed: true)
        precondition(greeting.step == .detach && greeting.message == "iPhone을 탈착해 확인해보세요")
        var renamed = AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 2)!
        precondition(renamed.receiveSpeech("초코야", isFinal: true, petName: "초코"))
        precondition(renamed.step == .achieved)
        precondition(AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 3)?.step == .achieved)
        precondition(AppPreferences.greetingWishStepsKey == "wishlist.greeting.completedSteps.v2",
                     "Old feeding-based progress cannot be reused for photo milestones")
        precondition(AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 2, replaysPerformance: true) == nil,
                     "A locked song cannot be replayed")
        precondition(AttachedWishProgress(wishID: "wink", greetingCompletedSteps: 3, replaysPerformance: true) == nil)
        var performance = AttachedWishProgress(wishID: "greeting", greetingCompletedSteps: 3, replaysPerformance: true)!
        precondition(performance.isPerformanceReplay && performance.step == .openingPerformance)
        precondition(!performance.receiveNameCall(utteranceID: 10) && !performance.receivePhotoCaptured())
        performance.finishCelebration()
        precondition(performance.step == .openingPerformance, "A reward timer cannot bypass the entry animation")
        performance.finishPerformanceOpening()
        precondition(performance.step == .singing)
        performance.finishSongPlayback(completed: false)
        precondition(performance.step == .singing)
        performance.finishSongPlayback(completed: true)
        precondition(performance.step == .detach && performance.greetingCompletedSteps == 3)
        print("PASS: ordered greeting/photo/name milestones, real capture gate, live naming, resume, duplicate rejection, and celebration")
    }
}
