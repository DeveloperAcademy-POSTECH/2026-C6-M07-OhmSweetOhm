// AppPreferences.swift
// 캐릭터 이름의 저장 키·기본값과 이름 호출 판정 규칙을 모읍니다.
// 이름을 저장하지 않았거나 빈 값이면 양파카를 사용합니다.
// 이름 자체와 야/아 호격을 허용하되, 초코우유처럼 긴 단어에 포함된 이름은 제외합니다. 정규식은 이 단어 경계를 지키기 위해 사용합니다.

import Foundation

nonisolated enum UTMode: String {
    case a, b
}

nonisolated enum AppPreferences {
    static let pendingWishIDKey = "wishlist.pendingAttachedWishID"
    static let userNameKey = "onboarding.userName"
    static let yampacaNameKey = "yangpaca.name"
    static let defaultPetName = "양파카"
    static let hasCompletedNamingKey = "onboarding.hasCompletedNaming"
    static let hasCompletedUTKey = "onboarding.hasCompletedAWorkflow"
    static let selectedUTModeKey = "onboarding.selectedUTMode"
    static let hasCompletedBInteractionGuideKey = "onboarding.hasCompletedBInteractionGuide"
    static let hasCompletedBFeedingIntroKey = "onboarding.hasCompletedBFeedingIntro"
    static let hasStartedTutorialKey = "onboarding.hasStartedFigmaTutorial"
    static let hasCompletedTutorialMemoryGuideKey = "onboarding.hasCompletedTutorialMemoryGuide"
    static let firstMeetingDateKey = "onboarding.firstMeetingDate"

    static func reset(defaults: UserDefaults = .standard) {
        for key in [pendingWishIDKey, userNameKey, yampacaNameKey, hasCompletedNamingKey, firstMeetingDateKey, hasCompletedUTKey, selectedUTModeKey,
                    hasCompletedBInteractionGuideKey, hasCompletedBFeedingIntroKey,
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

nonisolated enum PetNameRule {
    static func isCall(_ text: String, name: String) -> Bool {
        let name = AppPreferences.normalizedPetName(name).precomposedStringWithCanonicalMapping
        let nameWords = name.split(whereSeparator: \.isWhitespace)
        var escapedWords: [String] = []
        for word in nameWords {
            let escapedWord = NSRegularExpression.escapedPattern(for: String(word))
            escapedWords.append(escapedWord)
        }
        let escapedName = escapedWords.joined(separator: #"\s+"#)
        // Only a complete name-only utterance is a call; narration mentioning
        // the name must continue through ordinary story interpretation.
        let optionalCallingSuffix = #"(?:\s*[야아])?"#
        let pattern = #"^\s*"# + escapedName + optionalCallingSuffix + #"[\s\p{P}]*$"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        let text = text.precomposedStringWithCanonicalMapping
        return expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
