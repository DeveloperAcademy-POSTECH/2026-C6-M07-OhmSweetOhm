// AppPreferences.swift
// 캐릭터 이름의 저장 키·기본값과 이름 호출 판정 규칙을 모읍니다.
// 이름을 저장하지 않았거나 빈 값이면 양파카를 사용합니다.
// 이름 자체와 야/아 호격을 허용하되, 초코우유처럼 긴 단어에 포함된 이름은 제외합니다. 정규식은 이 단어 경계를 지키기 위해 사용합니다.

import Foundation

nonisolated enum AppPreferences {
    static let interactionModeKey = "yangpaca.interactionModeEnabled"
    static let demoConnectionKey = "demo.deviceConnected"
    static let hasSeenWishlistIntroductionKey = "wishlist.hasSeenIntroduction.v1"
    static let pendingWishPerformanceKey = "wishlist.pendingPerformance"
    static let pendingWishIDKey = "wishlist.pendingAttachedWishID"
    static let greetingWishStepsKey = "wishlist.greeting.completedSteps.v2"
    static let userNameKey = "onboarding.userName"
    static let yampacaNameKey = "yangpaca.name"
    static let defaultPetName = "양파카"
    static let hasCompletedUTKey = "onboarding.hasCompletedAWorkflow"
    static let hasStartedTutorialKey = "onboarding.hasStartedFigmaTutorial"
    static let hasCompletedTutorialMemoryGuideKey = "onboarding.hasCompletedTutorialMemoryGuide"
    static let firstMeetingDateKey = "onboarding.firstMeetingDate"

    static func reset(defaults: UserDefaults = .standard) {
        for key in [interactionModeKey, demoConnectionKey, "wishlist.greeting.completedSteps.v1", hasSeenWishlistIntroductionKey, pendingWishIDKey, pendingWishPerformanceKey, greetingWishStepsKey, userNameKey, yampacaNameKey, firstMeetingDateKey, hasCompletedUTKey,
                    hasStartedTutorialKey, hasCompletedTutorialMemoryGuideKey,
                    "personGazeNeutralX", "personGazeNeutralY",
                    "yampaca.audio.50cm.calibration.v5", "yampaca.audio.listening.50cm.v5",
                    "yampaca.audio.listening.50cm.v6"] {
            defaults.removeObject(forKey: key)
        }
    }

    static func normalizedPetName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return defaultPetName
        }
        return trimmed
    }

    static func petName(defaults: UserDefaults = .standard) -> String {
        if let savedName = defaults.string(forKey: yampacaNameKey) {
            return normalizedPetName(savedName)
        }
        return defaultPetName
    }
}

// Compatibility entry points for wish milestones and the onboarding guide.
// All matching and vocabulary now belong to NameCallRecognition.
nonisolated enum PetNameRule {
    static func isCall(_ text: String, name: String) -> Bool {
        NameCallRecognition.matches(text, name: name)
    }
}

nonisolated enum YangpacaNameCallRule {
    static var vocabulary: [String] { NameCallRecognition.vocabulary(for: AppPreferences.defaultPetName) }
    static func isCall(_ text: String) -> Bool { NameCallRecognition.matches(text) }
}

nonisolated enum OnboardingNameCallRule {
    static var vocabulary: [String] { YangpacaNameCallRule.vocabulary }
    static func isCall(_ text: String) -> Bool { NameCallRecognition.matches(text) }
}
