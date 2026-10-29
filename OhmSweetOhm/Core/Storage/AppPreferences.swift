import Foundation

nonisolated enum AppPreferences {
    static let yampacaNameKey = "yangpaca.name"
    static let defaultPetName = "양파카"

    static func normalizedPetName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultPetName : trimmed
    }

    static func petName(defaults: UserDefaults = .standard) -> String {
        normalizedPetName(defaults.string(forKey: yampacaNameKey) ?? defaultPetName)
    }
}

nonisolated enum PetNameRule {
    static func isCall(_ text: String, name: String) -> Bool {
        let name = AppPreferences.normalizedPetName(name).precomposedStringWithCanonicalMapping
        let escaped = name.split(whereSeparator: \.isWhitespace)
            .map { NSRegularExpression.escapedPattern(for: String($0)) }
            .joined(separator: #"\s+"#)
        // Match the name itself or a Korean vocative (초코야 / 콩아),
        // without matching it inside a longer word such as 초코우유.
        let pattern = #"(?<![\p{L}\p{N}_])"# + escaped + #"(?:\s*[야아])?(?![\p{L}\p{N}_])"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        let text = text.precomposedStringWithCanonicalMapping
        return expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
