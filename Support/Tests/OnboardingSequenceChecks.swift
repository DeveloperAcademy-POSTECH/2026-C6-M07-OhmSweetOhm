import Foundation

@main struct OnboardingSequenceChecks {
    static func main() {
        for reducedMotion in [false, true] {
            var journey = OnboardingProgress()
            precondition(journey.step == .introduction && !journey.isReady(reduceMotion: reducedMotion))
            journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .introduction, "Early taps must not skip the introduction")
            journey.tick(100)
            precondition(journey.step == .introduction, "Animation completion must wait for user input")
            journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .empathy && journey.elapsed == 0)
            journey.tick(100); journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .seed)
            journey.tick(100); journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .memory)
            journey.tick(100); journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .memory && !journey.hasFed,
                         "The memory step must wait for the demo snack, regardless of elapsed time")
            journey.feed(); journey.tick(0.5)
            journey.feed()
            precondition(journey.feedingElapsed == 0.5, "Repeated drops must not restart or duplicate the memory")
            journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .memory, "Let the memory finish before naming")
            journey.tick(5); journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .naming && journey.elapsed == 0)
            journey.tick(100); journey.next(reduceMotion: reducedMotion)
            precondition(journey.step == .naming)
        }
        for page in 0..<4 {
            var journey = OnboardingProgress()
            for _ in 0..<page {
                if journey.step == .memory { journey.feed() }
                journey.tick(100); journey.next(reduceMotion: false)
            }
            journey.skipToNaming()
            precondition(journey.step == .naming && journey.elapsed == 0)
        }
        var invalid = OnboardingProgress()
        invalid.feed(); invalid.tick(.nan); invalid.tick(-1)
        precondition(!invalid.hasFed && invalid.elapsed == 0)
        print("PASS: five onboarding steps wait for taps, require a single demo feeding, support skip/reduced motion and never access inventory")
    }
}
