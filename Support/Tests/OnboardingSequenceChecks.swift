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
        precondition(journey.elapsed == 100, "Revealing the message must not restart the wave")
        journey.tick(100)
        precondition(journey.step == .firstMeeting, "The keepsake must remain until another tap")
        journey.next()
        precondition(journey.step == .finished, "The second tap opens home")
        journey.next()
        precondition(journey.step == .finished)
        print("PASS: greeting → first meeting → home waits for taps and keeps animation time continuous")
    }
}
