import Foundation

/// One source for accepted calls and acoustic vocabulary, shared by every session.
nonisolated enum NameCallRecognition {
    private static let aliases = [
        "양파", "양파파", "양파카", "양파까", "양파가", "양파캬", "양파커", "양파캐", "양파코",
        "얌파카", "얌파까", "얌파가", "얀파카", "앙파카", "영파카",
        "양바카", "양바까", "양빠카", "양박카", "양박아", "양빠까", "알파카"
    ]
    private static let defaultPattern = makePattern(names: aliases)

    static func vocabulary(for name: String) -> [String] {
        let name = AppPreferences.normalizedPetName(name)
        let names = name == AppPreferences.defaultPetName ? aliases : [name]
        return names.flatMap { [$0, $0 + "야", $0 + "아", "저기 " + $0] }
    }

    static func matches(_ text: String, name: String = AppPreferences.defaultPetName) -> Bool {
        let name = AppPreferences.normalizedPetName(name)
        guard !compact(name).isEmpty else { return false }
        let pattern = name == AppPreferences.defaultPetName ? defaultPattern : makePattern(names: [name])
        let text = compact(text)
        guard !text.isEmpty else { return false }
        return pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func compact(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().filter {
            !$0.isWhitespace && !$0.isPunctuation && !$0.isSymbol
        }
    }

    private static func makePattern(names: [String]) -> NSRegularExpression {
        let alternatives = names.map { NSRegularExpression.escapedPattern(for: compact($0)) }
            .filter { !$0.isEmpty }.sorted { $0.count > $1.count }.joined(separator: "|")
        // Early prefixes are accepted as calls, but a complete sentence mentioning
        // onions or a name is not. No edit-distance match against arbitrary speech.
        return try! NSRegularExpression(pattern: "^(?:어|음|저기|야)?(?:(?:\(alternatives))[야아]*요?)+$")
    }
}

/// Recognition revisions (양파 → 양파카 → 양파카야) represent one physical call.
/// No timer or final-result gate: the first accepted partial result wins.
nonisolated struct NameCallDetector {
    private var reactedIDs: Set<UInt64> = []
    private var recentIDs: [UInt64] = []

    mutating func receive(_ text: String, utteranceID: UInt64, name: String) -> Bool {
        guard NameCallRecognition.matches(text, name: name),
              reactedIDs.insert(utteranceID).inserted else { return false }
        recentIDs.append(utteranceID)
        if recentIDs.count > 64 { reactedIDs.remove(recentIDs.removeFirst()) }
        return true
    }
}
