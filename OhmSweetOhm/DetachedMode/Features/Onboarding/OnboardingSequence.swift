import Foundation

/// First-time users follow the tutorial before entering their first attached interaction.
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
