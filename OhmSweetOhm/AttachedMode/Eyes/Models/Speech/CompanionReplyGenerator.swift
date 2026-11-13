import Foundation
import FoundationModels

/// Uses the system's default guardrails. A failed/late generation is never displayed.
@MainActor
enum CompanionReplyGenerator {
    static func generate(_ story: String, history: [String]) async throws -> String {
        let model = SystemLanguageModel.default
        guard case .available = model.availability,
              model.supportsLocale(Locale(identifier: "ko-KR")) else { throw CancellationError() }
        let previous = history.suffix(3).joined(separator: "\n")
        let context = previous.isEmpty ? "" : "이전 이야기:\n" + previous + "\n"
        let prompt = "예시 이야기: 오늘 친구와 산책해서 즐거웠어.\n예시 대답: 나도 같이 걷고 싶다!\n\n"
            + context + "지금 들은 이야기:\n" + story
            + "\n이 이야기를 들은 양파카가 친구에게 직접 하는 짧은 대답만 써."
        let session = LanguageModelSession(model: model, instructions: """
        너는 친구 이야기를 듣는 양파카야. 상대에게 직접 말을 건네듯 쉬운 한국어로 24자 이내 한 문장만 대답해.
        내용을 다시 요약하지 말고 네 감상이나 궁금한 점을 말해. 말하지 않은 사실은 지어내지 마.
        설명, 제목, 화자 이름은 쓰지 마.
        """)
        return try await session.respond(to: prompt,
            options: GenerationOptions(temperature: 0.3, maximumResponseTokens: 48)).content
    }
}
