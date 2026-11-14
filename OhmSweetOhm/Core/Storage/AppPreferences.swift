// AppPreferences.swift
// 캐릭터 이름의 저장 키·기본값과 이름 호출 판정 규칙을 모읍니다.
// 이름을 저장하지 않았거나 빈 값이면 양파카를 사용합니다.
// 이름 자체와 야/아 호격을 허용하되, 초코우유처럼 긴 단어에 포함된 이름은 제외합니다. 정규식은 이 단어 경계를 지키기 위해 사용합니다.

import Foundation

nonisolated enum AppPreferences {
    static let pendingWishIDKey = "wishlist.pendingAttachedWishID"
    static let greetingWishStepsKey = "wishlist.greeting.completedSteps.v1"
    static let userNameKey = "onboarding.userName"
    static let yampacaNameKey = "yangpaca.name"
    static let defaultPetName = "양파카"
    static let hasCompletedUTKey = "onboarding.hasCompletedAWorkflow"
    static let hasStartedTutorialKey = "onboarding.hasStartedFigmaTutorial"
    static let hasCompletedTutorialMemoryGuideKey = "onboarding.hasCompletedTutorialMemoryGuide"
    static let firstMeetingDateKey = "onboarding.firstMeetingDate"

    static func reset(defaults: UserDefaults = .standard) {
        for key in [pendingWishIDKey, greetingWishStepsKey, userNameKey, yampacaNameKey, firstMeetingDateKey, hasCompletedUTKey,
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
        if name == AppPreferences.defaultPetName {
            return YangpacaNameCallRule.isCall(text)
        }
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

/// Shared by onboarding and normal interaction. Accept plausible three-syllable
/// transcriptions, but require a complete call rather than a name inside a story.
nonisolated enum YangpacaNameCallRule {
    private static let names = [
        "양파카", "양파까", "양파가", "양파캬", "양파커", "양파캐", "양파코",
        "얌파카", "얌파까", "얌파가", "얀파카", "앙파카", "영파카",
        "양바카", "양바까", "양빠카", "양박카", "양박아", "양빠까", "알파카"
    ]
    static let vocabulary = [
        "양파카", "양파카야", "양파카아", "양 파카", "양파 카",
        "양파카야 양파카야", "양파카 양파카", "저기 양파카야", "양파카요"
    ]

    static func isCall(_ text: String) -> Bool {
        let compact = text.precomposedStringWithCanonicalMapping.filter {
            !$0.isWhitespace && !$0.isPunctuation && !$0.isSymbol
        }
        // Allow a lead-in, stretched vocatives, and repeated calls. Keep the whole
        // utterance anchored so stories such as “양파가 맛있어” do not pass.
        let alternatives = names.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let pattern = "^(?:(?:어|음|저기|야))?(?:(?:\(alternatives))[야아]*[요]?)+$"
        return compact.range(of: pattern, options: .regularExpression) != nil
    }
}

/// Keep the tutorial on exactly the same matching rule as ordinary name calls.
nonisolated enum OnboardingNameCallRule {
    static let vocabulary = YangpacaNameCallRule.vocabulary
    static func isCall(_ text: String) -> Bool { YangpacaNameCallRule.isCall(text) }
}
