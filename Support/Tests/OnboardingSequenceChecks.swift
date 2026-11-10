import Foundation

@main struct OnboardingSequenceChecks {
    static func main() {
        var journey = OnboardingProgress()
        precondition(journey.step == .greeting)
        journey.tick(.nan)
        journey.tick(.infinity)
        journey.tick(-1)
        precondition(journey.elapsed == 0)
        journey.tick(100)
        precondition(journey.step == .greeting, "Waving must wait for a tap")
        journey.next()
        precondition(journey.step == .firstMeeting, "The first tap must reveal the first-meeting message")
        journey.previous()
        precondition(journey.step == .greeting, "Back returns to the previous story")
        precondition(journey.elapsed == 100, "Back must preserve the animation clock")
        journey.previous()
        precondition(journey.step == .greeting)
        journey.next()
        precondition(journey.elapsed == 100, "Revealing the message must not restart the wave")
        journey.tick(100)
        precondition(journey.step == .firstMeeting, "The keepsake must remain until another tap")
        journey.next()
        precondition(journey.step == .finished, "The second tap completes the greeting")
        journey.next()
        precondition(journey.step == .finished)
        precondition(OnboardingApproach.fraction(at: 0, reduceMotion: false) == 0)
        precondition(OnboardingApproach.fraction(at: 1, reduceMotion: false) == 0,
                     "Keep the wave before approaching")
        precondition(!OnboardingApproach.isReady(at: 3.5, reduceMotion: false),
                     "Name input must wait until the character reaches the screen")
        precondition(OnboardingApproach.isReady(at: 3.6, reduceMotion: false))
        precondition(OnboardingApproach.fraction(at: 3.6, reduceMotion: false) == 1)
        precondition(OnboardingApproach.isReady(at: 0, reduceMotion: true))
        precondition(OnboardingApproach.fraction(at: 0, reduceMotion: true) == 1)
        print("PASS: greeting waits for taps; naming waits for the approach and supports Reduce Motion")
    }
}
