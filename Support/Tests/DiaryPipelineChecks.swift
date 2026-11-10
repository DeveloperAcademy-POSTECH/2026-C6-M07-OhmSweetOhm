import Foundation

@main struct DiaryPipelineChecks {
    enum Failure: Error { case model }
    @MainActor static func main() async {
        let story = "영상을 봤는데 재밌었어."
        let thought = "어떤 영상이 그렇게 재밌었을까? 나도 궁금해."
        var requests: [Int] = []
        var failWriter = false
        var checkpointPublished = false
        let pipeline = DiaryGenerationPipeline(respond: { _, _, tokens in
            requests.append(tokens)
            if failWriter { throw Failure.model }
            switch tokens {
            case 240: return thought
            case 100: return "통과"
            case 80:
                precondition(checkpointPublished, "Publish the accepted body before optional title generation")
                throw Failure.model
            default: preconditionFailure("Unexpected stage")
            }
        }, publish: { if $0 != nil { checkpointPublished = true } })
        await pipeline.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(requests == [240, 100, 80])
        precondition(pipeline.result?.observation.diary == thought)
        precondition(pipeline.result?.observation.cardDiary == thought)
        precondition(pipeline.result?.rawTranscript == story)
        precondition(pipeline.result?.observation.usedSafeWording == false)
        precondition(pipeline.errorMessage == nil, "A title failure must not discard the actual body")

        failWriter = true
        await pipeline.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(pipeline.result == nil, "A later failed attempt must never retain an earlier result")
        precondition(pipeline.errorMessage != nil, "Failure must be explicit, without fixed diary prose")

        var rejectedCalls = 0
        let rejected = DiaryGenerationPipeline(respond: { _, _, tokens in
            rejectedCalls += 1
            return tokens == 240 ? thought : "오류"
        })
        await rejected.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(rejectedCalls == 4, "Bound retries and never request a title for rejected text")
        precondition(rejected.result == nil && rejected.errorMessage != nil)

        let cancelled = DiaryGenerationPipeline(respond: { _, _, tokens in
            if tokens == 80 { throw CancellationError() }
            return tokens == 240 ? thought : "통과"
        })
        await cancelled.generate(story: story, rawTranscript: story, memory: "", events: [], dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
        precondition(cancelled.result == nil && cancelled.errorMessage == nil)
        print("PASS: pipeline stages, body checkpoint, title failure, rejection, bounded retries, cancellation, and stale-result isolation")
    }
}
