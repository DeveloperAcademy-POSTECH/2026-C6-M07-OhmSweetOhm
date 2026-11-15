import UIKit

/// Matches JournalView's proportional 0.61-width text area and 0.035-width font.
@MainActor
enum DiaryCardTextLayout {
    static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// A compression failure must not discard an already verified full diary.
    static func preview(interactions: [String], facts: [String], fullDiary: String) -> String {
        func sentences(_ text: String) -> [String] {
            text.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\n", options: .regularExpression)
                .components(separatedBy: .newlines).map(normalized).filter { !$0.isEmpty }
        }
        let action = interactions.flatMap(sentences).first
        let story = facts.first(where: fits) ?? facts.flatMap(sentences).first
        if let action, let story, fits(action + " " + story) { return action + " " + story }
        if let story, fits(story) { return story }
        if let action, fits(action) { return action }
        return sentences(fullDiary).first(where: fits)
            ?? "지구인이 들려준 긴 이야기를 일지에 담아두었다."
    }

    static func fits(_ text: String) -> Bool {
        AppTypography.register()
        let font = UIFont(name: "BMJUA", size: 14) ?? UIFont.systemFont(ofSize: 14)
        let storage = NSTextStorage(string: normalized(text), attributes: [.font: font])
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 244, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        var lines = 0
        manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) {
            _, _, _, _, _ in lines += 1
        }
        return !text.isEmpty && lines <= 4
    }
}
