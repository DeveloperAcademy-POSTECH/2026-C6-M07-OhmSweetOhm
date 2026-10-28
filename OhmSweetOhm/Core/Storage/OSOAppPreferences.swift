import Foundation

enum OSOAppPreferences {
    static let yampacaNameKey = "yampaca.name.v1"
    static let defaultName = "양파카"

    static var petName: String {
        let value = UserDefaults.standard.string(forKey: yampacaNameKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? defaultName : value
    }

    static func isNameCall(_ text: String, name: String) -> Bool {
        func normalized(_ value: String) -> String {
            value.precomposedStringWithCanonicalMapping.lowercased().filter {
                !$0.isWhitespace && !$0.isPunctuation
            }
        }
        let name = normalized(name)
        guard !name.isEmpty else { return false }
        let text = normalized(text)
        return [name, name + "야", name + "아"].contains(text)
    }
}
