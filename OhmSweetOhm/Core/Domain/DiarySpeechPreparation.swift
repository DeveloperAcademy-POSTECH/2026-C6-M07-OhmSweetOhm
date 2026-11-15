import Foundation

/// Prepares a reading copy only. The captured transcript and event counts stay unchanged.
nonisolated enum DiarySpeechPreparation {
    static func chunks(_ transcript: String, maximumCharacters: Int = 500) -> [String] {
        var text = transcript.replacingOccurrences(of: #"(?<=[가-힣])\s*\n\s*(?=(?:다|요|어)[.!?])"#,
            with: "", options: .regularExpression)
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // Repeated vocatives are recognition noise, not separate life events or counted interactions.
        text = text.replacingOccurrences(of: #"(?:^|(?<=\s))(?:(?:양파카|양파커|명파카|명\s*파|양파|파카|커|양)\s+){2,}"#,
            with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s+([.!?])"#, with: "$1", options: .regularExpression)
        let pieces = text.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\n", options: .regularExpression)
            .components(separatedBy: .newlines)
        var seen = Set<String>()
        var result: [String] = []
        var pending = ""
        for piece in pieces {
            let sentence = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sentence.isEmpty else { continue }
            let key = sentence.filter { !$0.isWhitespace }
            // Deduplicate exact recognition repeats only; retain corrections and negations.
            guard seen.insert(key).inserted else { continue }
            if !pending.isEmpty && pending.count + sentence.count + 1 > maximumCharacters {
                result.append(pending)
                pending = ""
            }
            var remainder = sentence[...]
            while remainder.count > maximumCharacters {
                if !pending.isEmpty { result.append(pending); pending = "" }
                result.append(String(remainder.prefix(maximumCharacters)))
                remainder = remainder.dropFirst(maximumCharacters)
            }
            if !remainder.isEmpty { pending += (pending.isEmpty ? "" : " ") + remainder }
        }
        if !pending.isEmpty { result.append(pending) }
        return result
    }
}
