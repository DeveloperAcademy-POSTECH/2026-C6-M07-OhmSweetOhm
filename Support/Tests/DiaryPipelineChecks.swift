import Foundation

@main struct DiaryPipelineChecks {
    enum Failure: Error { case model }
    @MainActor static func main() async {
        let story = "영상을 봤는데 재밌었어."
        let thought = "지구인이 영상을 보고 즐거워했다. 나도 어떤 영상인지 궁금하다."
        var requests: [Int] = []
        var reviews = 0
        var published = false
        let pipeline = DiaryGenerationPipeline(respond: { _, _, tokens in
            requests.append(tokens)
            if tokens == 160 { return thought + " 세 번째 문장은 생략한다." }
            precondition(tokens == 80 && published)
            throw Failure.model
        }, review: { _, _ in reviews += 1; return "차단" }, publish: { if $0 != nil { published = true } })
        await pipeline.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(requests == [160, 80] && reviews == 0)
        precondition(pipeline.result?.observation.diary == thought)
        precondition(pipeline.result?.observation.cardDiary == thought)
        precondition(pipeline.result?.rawTranscript == story && pipeline.errorMessage == nil)

        var attempts = 0
        let retry = DiaryGenerationPipeline(respond: { _, _, tokens in
            if tokens == 80 { return "영상 이야기" }
            attempts += 1
            return attempts < 3 ? story : thought
        })
        await retry.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(attempts == 3 && retry.result?.observation.diary == thought)
        precondition(DiarySessionText.shortObservation(String(repeating: "가", count: 121)) == nil)

        let refused = DiaryGenerationPipeline(respond: { _, _, _ in
            "지구인이 이야기했다. 나는 들었다. 죄송하지만 도와드릴 수 없어요."
        })
        await refused.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(refused.result == nil && refused.errorMessage != nil)

        let cancelled = DiaryGenerationPipeline(respond: { _, _, tokens in
            if tokens == 80 { throw CancellationError() }
            return thought
        })
        await cancelled.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(cancelled.result == nil && cancelled.errorMessage == nil)
        print("PASS: short diary, no secondary review, retry, refusal, title failure and cancellation")
    }
}
