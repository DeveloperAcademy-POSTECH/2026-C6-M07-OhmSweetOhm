import Foundation

/// Safe observer-voice fallback when optional model styling/compression is rejected.
/// Source facts remain internal; a diary describes Yangpaca's response to them.
nonisolated enum DiaryPerspective {
    /// Different summarized facts can select the same safe reaction.
    /// Render that reaction once, keeping its first position.
    static func uniqueParagraphs(_ paragraphs: [String]) -> [String] {
        var seen = Set<String>()
        return paragraphs.filter { paragraph in
            let key = paragraph.filter { !$0.isWhitespace && !$0.isPunctuation }
            return !key.isEmpty && seen.insert(key).inserted
        }
    }

    static func fallback(for fact: String) -> String {
        if ["속상", "힘들", "아팠", "불행", "행복하지", "좋지 않", "좋지않", "슬펐", "슬프", "슬퍼", "슬픔", "화났", "지쳤"].contains(where: fact.contains) {
            return "지구인의 이야기가 괜히 마음에 걸린다. 오늘은 조용히 곁에 더 있고 싶다."
        }
        if fact.contains("커피") {
            return "커피가 그렇게 대단한 건가? 당근보다 맛있을 리는 없는데!"
        }
        if ["학식", "음식", "맛없", "맛 없"].contains(where: fact.contains),
           ["맛없", "맛 없", "실망"].contains(where: fact.contains) {
            return "그렇게 맛이 없었다니. 내가 좋아하는 당근이라도 먹지 그랬어."
        }
        if ["하루", "시간"].contains(where: fact.contains) {
            return "지구인의 시간은 참 신기하다. 바쁜 하루에도 쉴 여유는 있어야지."
        }
        if ["행복", "좋았", "즐거"].contains(where: fact.contains) {
            return "지구인이 좋아하니 나도 괜히 기분이 좋다. 다음에 만나면 더 들려줬으면 좋겠다."
        }
        return "지구인 세상에는 궁금한 게 참 많다. 다음에 만나면 더 물어봐야지."
    }
}
