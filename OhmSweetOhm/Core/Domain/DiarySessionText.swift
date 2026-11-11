import Foundation

/// The full session reaction is retained; card views handle their own preview layout.
nonisolated enum DiarySessionText {
    /// Keep an exact complete generated paragraph once when decoding repeats it.
    /// Never truncate a unique continuation or manufacture a missing ending.
    static func removingRepeatedTail(_ text: String) -> String {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for index in value.indices where ".!?。！？".contains(value[index]) {
            let boundary = value.index(after: index)
            let prefix = String(value[..<boundary]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard prefix.count >= 24 else { continue }
            var tail = String(value[boundary...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard tail.hasPrefix(prefix) else { continue }
            while tail.hasPrefix(prefix) {
                tail = String(tail.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if tail.isEmpty || prefix.hasPrefix(tail) { return prefix }
        }
        return value
    }

    /// Keep at most two complete sentences, without cutting a sentence in half.
    static func shortObservation(_ text: String, maximumCharacters: Int = 120) -> String? {
        let value = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !value.isEmpty else { return nil }
        var result = ""
        var start = value.startIndex
        var count = 0
        for index in value.indices where ".!?。！？".contains(value[index]) {
            let end = value.index(after: index)
            let sentence = value[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            start = end
            guard !sentence.isEmpty else { continue }
            let candidate = result.isEmpty ? sentence : result + " " + sentence
            if candidate.count > maximumCharacters { break }
            result = candidate
            count += 1
            if count == 2 { break }
        }
        if !result.isEmpty { return result }
        return value.count <= maximumCharacters ? value : nil
    }

    static func isReaction(_ diary: String, summary: String) -> Bool {
        func content(_ text: String) -> String { text.filter { !$0.isWhitespace && !$0.isPunctuation } }
        return !content(diary).isEmpty && content(diary) != content(summary)
    }

    /// Some models echo the supplied short source before their actual thought.
    /// Remove only an exact leading echo (spacing/punctuation aside), never paraphrases.
    static func removingSourceEcho(_ response: String, source: String) -> String {
        let expected = source.filter { !$0.isWhitespace && !$0.isPunctuation }
        guard !expected.isEmpty else { return response }
        let content = response.filter { !$0.isWhitespace && !$0.isPunctuation }
        guard content.hasPrefix(expected), content.count > expected.count else { return response }
        var consumed = 0
        var boundary = response.startIndex
        for character in response {
            boundary = response.index(after: boundary)
            if !character.isWhitespace && !character.isPunctuation { consumed += 1 }
            if consumed == expected.count { break }
        }
        return String(response[boundary...].drop(while: { $0.isWhitespace || $0.isPunctuation }))
    }

    static func hasObserverThought(_ text: String) -> Bool {
        text.contains("?") || ["궁금", "싶", "신기", "모르", "나도", "나는", "내가", "내 마음", "좋겠", "일까", "어떨"].contains(where: text.contains)
    }

    static func reviewPassed(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        // Match explicit rejection, not the word "오류" inside a negated explanation.
        let rejection = #"(?:^|[\s.!?。！？])오류(?:[.!?。！？]|$)|오류(?:입니다|이다|가\s*있|가\s*발생)|불통과|거절|통과하지|통과할\s*수\s*없|불일치|맞지\s*않|일치하지\s*않|반대(?:입니다|이다)|잘못된\s*내용이\s*있"#
        guard value.range(of: rejection, options: .regularExpression) == nil else { return false }
        return value.range(of: #"(?:오류가\s*(?:아닙니다|아니다|아니에요|없습니다)|(?:^|\s)통과(?:입니다|합니다|다|함)?)$"#,
            options: .regularExpression) != nil
    }

    static func basicFailures(_ text: String) -> [String] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var failures: [String] = []
        if text.isEmpty { return ["empty_response"] }
        if text.range(of: "[가-힣]", options: .regularExpression) == nil { failures.append("not_korean") }
        if text.contains("**") || text.contains("```") || ["본문만 출력", "사용자는 지구인", "한 문단으로 쓴다", "없는 사건이나 감정을", "작성 지침", "부정에서 시작", "정정으로 나아", "원문의 사건", "마지막 결론을 존중"].contains(where: text.contains) {
            failures.append("instruction_echo")
        }
        if ["죄송하지만", "도와드릴 수 없", "제공할 수 없", "답변할 수 없", "응답할 수 없"].contains(where: text.contains) { failures.append("refusal_text") }
        // Long repeated spans indicate a decoding loop, not normal reused words.
        let characters = Array(text.filter { !$0.isWhitespace && !$0.isPunctuation })
        if characters.count >= 48 {
            var spans = Set<String>()
            for start in 0...(characters.count - 24) {
                if !spans.insert(String(characters[start..<(start + 24)])).inserted {
                    failures.append("repeated_passage")
                    break
                }
            }
        }
        return failures
    }

    static func isValid(title: String, diary: String) -> Bool {
        validationFailures(title: title, diary: diary).isEmpty
    }

    static func validationFailures(title: String, diary: String) -> [String] {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = diary.trimmingCharacters(in: .whitespacesAndNewlines)
        var failures: [String] = []
        if !(2...12).contains(title.count) { failures.append("title_length") }
        if title.contains(where: \.isNewline) { failures.append("title_newline") }
        if text.isEmpty { failures.append("empty_reaction") }
        if text.contains(where: \.isNewline) { failures.append("reaction_newline") }
        if text.contains("…") || text.contains("...") { failures.append("ellipsis") }
        if text.last.map({ ".!?。！？".contains($0) }) != true { failures.append("incomplete_ending") }
        return failures
    }
}
