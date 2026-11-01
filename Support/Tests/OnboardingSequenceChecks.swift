import Foundation

@main struct OnboardingSequenceChecks {
    static func main() {
        precondition(OnboardingSequence.stage(at: 0, reduceMotion: false) == .arrival)
        precondition(OnboardingSequence.stage(at: 1.8, reduceMotion: false) == .meeting)
        precondition(OnboardingSequence.stage(at: 4.5, reduceMotion: false) == .approach)
        precondition(OnboardingSequence.stage(at: 7.1, reduceMotion: false) == .naming)
        precondition(OnboardingSequence.stage(at: 1000, reduceMotion: false) == .naming)
        precondition(OnboardingSequence.approachProgress(at: 0, reduceMotion: false) == 0)
        precondition(OnboardingSequence.approachProgress(at: 7.1, reduceMotion: false) == 1)
        var previous: Float = 0
        for index in 0...100 {
            let progress = OnboardingSequence.approachProgress(at: 4.5 + 2.6 * Double(index) / 100, reduceMotion: false)
            precondition(progress >= previous && (0...1).contains(progress))
            previous = progress
        }
        precondition(OnboardingSequence.stage(at: 0.2, reduceMotion: true) == .meeting)
        precondition(OnboardingSequence.stage(at: 1.7, reduceMotion: true) == .naming)
        precondition(OnboardingSequence.approachProgress(at: 0, reduceMotion: true) == 0)
        precondition(OnboardingSequence.approachProgress(at: 1.5, reduceMotion: true) == 1)
        for reduceMotion in [false, true] {
            var elapsed: TimeInterval = 0
            for _ in 0..<1000 {
                elapsed = OnboardingSequence.advancedElapsed(elapsed, by: 0.1,
                                                             hasContinued: false, reduceMotion: reduceMotion)
            }
            precondition(OnboardingSequence.stage(at: elapsed, reduceMotion: reduceMotion) == .meeting,
                         "The greeting must wait indefinitely for a screen tap")
            elapsed = OnboardingSequence.advancedElapsed(elapsed, by: 0.01,
                                                         hasContinued: true, reduceMotion: reduceMotion)
            precondition(OnboardingSequence.stage(at: elapsed, reduceMotion: reduceMotion) == .approach)
            elapsed = OnboardingSequence.advancedElapsed(elapsed, by: 3,
                                                         hasContinued: true, reduceMotion: reduceMotion)
            precondition(OnboardingSequence.stage(at: elapsed, reduceMotion: reduceMotion) == .naming)
        }
        print("PASS: arrival -> meeting/date -> happy approach -> naming, bounded smooth zoom and reduced-motion timeline")
    }
}
