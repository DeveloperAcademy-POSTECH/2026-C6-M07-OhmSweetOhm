import Foundation

/// A short, grounded observation in the pet's voice.
nonisolated enum DiaryReactionPrompt {
    // The model interprets the speaker's story from the pet's perspective.
    static let instructions = """
    너는 친구 이야기를 듣는 양파카야. 이야기의 실제 내용에 대해 네가 느끼거나 궁금한 점을 쉬운 한국어로 한두 문장만 써.
    실제로 말한 사실만 쓰고 날짜, 날씨, 장면이나 이유를 지어내지 마. 억지로 동의할 필요는 없어.
    시나 소설, 제목, 목록 없이 양파카가 직접 말하는 내용만 써.
    """

    static func make(story: String, interactions: [String]) -> String {
        "예시 이야기: 오늘 강아지랑 산책해서 즐거웠어.\n예시 답변: 강아지와 걸어서 즐거웠구나. 나도 같이 걷고 싶어.\n\n들려준 이야기:\n" + story
            + (interactions.isEmpty ? "" : "\n함께 겪은 일:\n" + interactions.joined(separator: " "))
            + "\n이 이야기에 대한 양파카의 짧은 생각만 적어줘."
    }

    static func makeReview(story: String, interactions: [String], candidate: String) -> String {
        "지구인(사용자)이 말한 내용:\n" + story
            + (interactions.isEmpty ? "" : "\n확인된 상호작용:\n" + interactions.joined(separator: " "))
            + "\n양파카(듣는 친구)의 답변:\n" + candidate
            + "\n답변이 이야기의 사실이나 감정의 주체를 바꾸거나, 없는 경험을 사실로 말하나요? 양파카의 감상·공감·바람·기대는 허용하지만, 사용자가 말하지 않은 감정을 추가하면 오류야. 질문이 있다면 이미 말한 내용을 다시 묻는지도 확인해. 마지막 감정에 맞고 사실을 바꾸지 않으면 통과, 아니면 오류라고만 답해줘."
    }

}
