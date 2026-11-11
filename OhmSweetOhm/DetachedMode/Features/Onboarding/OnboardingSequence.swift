import Foundation

/// Every launch follows the same tutorial; attachment is the only route into the first interaction.
nonisolated enum OnboardingLaunchStage {
    case splash, tutorial, tutorialConnection, attachmentGuide, home

    var next: Self {
        switch self {
        case .splash: .tutorial
        case .tutorial: .tutorialConnection
        case .tutorialConnection: .attachmentGuide
        case .attachmentGuide, .home: .home
        }
    }
}
