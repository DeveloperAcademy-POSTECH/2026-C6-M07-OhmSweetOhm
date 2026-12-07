import Foundation

@main struct OnboardingSequenceChecks {
    static func main() {
        let stages: [OnboardingLaunchStage] = [.splash, .tutorial, .tutorialConnection, .attachmentGuide, .home]
        for index in 0..<(stages.count - 1) {
            precondition(stages[index].next == stages[index + 1])
        }
        precondition(OnboardingLaunchStage.home.next == .home)
        print("PASS: splash always leads to the tutorial, connection, attachment, then home")
    }
}
