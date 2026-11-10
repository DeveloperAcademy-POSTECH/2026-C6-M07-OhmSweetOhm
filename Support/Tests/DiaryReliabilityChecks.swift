import Foundation

@main struct DiaryReliabilityChecks {
    @MainActor static func main() async {
        let raw = "양파커\n양파커\n명파카 양파카 양파카 오늘 일을 미뤘다. 시간이 지나 있었\n다. 오늘 일을 미뤘다. 하지만 끝내고 나니 좋았다.\n아니, 좋았던 건 아니고 아쉬웠다."
        let chunks = DiarySpeechPreparation.chunks(raw, maximumCharacters: 60)
        let prepared = chunks.joined(separator: " ")
        precondition(!prepared.contains("양파커"))
        precondition(prepared.contains("시간이 지나 있었다."))
        precondition(prepared.components(separatedBy: "오늘 일을 미뤘다.").count == 2)
        precondition(prepared.contains("좋았다.") && prepared.contains("좋았던 건 아니고 아쉬웠다."))
        precondition(chunks.allSatisfy { !$0.isEmpty && $0.count <= 60 })
        precondition(raw.contains("양파커")) // the original transcript was not rewritten

        let coffeeThought = DiaryPerspective.fallback(for: "지구인이 커피를 마셔서 행복했다고 했다.")
        precondition(coffeeThought == "커피가 그렇게 대단한 건가? 당근보다 맛있을 리는 없는데!")
        precondition(!coffeeThought.contains("지구인이 커피를 마셔서"))
        let dayThought = DiaryPerspective.fallback(for: "지구인이 하루가 금방 지나갔다고 했다.")
        precondition(dayThought.contains("쉴 여유"))
        let sadThought = DiaryPerspective.fallback(for: "지구인이 레이싱 게임에서 꼴찌해서 슬프다고 했다.")
        precondition(sadThought.contains("곁에"), "Present-tense sadness must not select the generic curiosity fallback")
        let generic = DiaryPerspective.fallback(for: "지구인이 게임을 했다.")
        let reactions = DiaryPerspective.uniqueParagraphs([generic, sadThought, generic, " "])
        precondition(reactions == [generic, sadThought], "A summary split into facts must not duplicate identical fallback paragraphs")
        let sessionDiary = "지구인은 밥도 먹고 레이싱 게임도 했다고 했다. 꼴찌가 그렇게 속상한 건가? 다음엔 내가 응원하고 싶다."
        precondition(DiarySessionText.isValid(title: "다음엔 내 응원도", diary: sessionDiary))
        precondition(!DiarySessionText.isValid(title: "지구인의 하루", diary: "밥 이야기가 신기하다.\n\n게임도 신기하다."))
        let longReaction = "지구인은 집에서 밥을 먹고 레이싱 게임에서 꼴찌해서 슬펐다고 했다. 나는 꼴찌가 얼마나 속상한 건지 아직 잘 모르겠다. 그래도 다음에는 지구인 곁에서 응원하고 싶다."
        precondition(longReaction.count > 70)
        precondition(DiarySessionText.isValid(title: "지구인의 하루", diary: longReaction), "A coherent reaction over 70 characters must remain available in full")
        precondition(DiarySessionText.isValid(title: "지구인의 하루", diary: "지구인의 이야기를 들었다. 궁금한 게 많다. 다음엔 물어봐야지. 내가 응원해도 되려나?"))
        precondition(!DiarySessionText.isValid(title: "지구인의 하루", diary: "생각하다가..."))
        precondition(!DiarySessionText.isReaction("지구인이 밥을 먹었다!", summary: "지구인이 밥을 먹었다."))
        precondition(DiarySessionText.isReaction("지구인은 밥도 먹고 게임도 했다니. 다음엔 나도 응원하고 싶다.", summary: "지구인은 밥을 먹었고 게임에서 꼴찌했다."))
        precondition(DiarySessionText.basicFailures("지구인이 영상을 보느라 일을 못 끝냈다니. 그렇게 재밌으면 나도 한 번 보고 싶은데, 할 일은 누가 해주지?").isEmpty)
        precondition(DiarySessionText.basicFailures("본문만 출력하고 한 문단으로 쓴다.").contains("instruction_echo"))
        let repeated = String(repeating: "지구인의 이야기는 아주 신기하고 나는 아직도 모르는 일이 너무 많다고 생각했다. ", count: 3)
        precondition(DiarySessionText.basicFailures(repeated).contains("repeated_passage"))
        precondition(!DiarySessionText.hasObserverThought("지구인이 영상을 보다가 일을 다 못 끝냈다고 했다."))
        precondition(DiarySessionText.hasObserverThought("재밌는 영상을 보면 왜 시간이 빨리 갈까? 나도 궁금하다."))
        precondition(DiarySessionText.reviewPassed("일지가 제공된 내용과 일치합니다. 통과"))
        precondition(!DiarySessionText.reviewPassed("원문에 없는 일이 있으므로 오류. 통과"))
        precondition(!DiarySessionText.reviewPassed("통과할 수 없습니다."))
        let echoed = "밥 먹고 영상을 봤어. 그렇게 재밌는 게 뭘까?"
        precondition(DiarySessionText.removingSourceEcho(echoed, source: "밥 먹고 영상을 봤어.") == "그렇게 재밌는 게 뭘까?")
        precondition(DiarySessionText.removingSourceEcho("지구인이 영상을 봤단다. 신기하다!", source: "나는 영상을 봤어.") == "지구인이 영상을 봤단다. 신기하다!")
        precondition(DiarySessionText.reviewPassed("추가된 실제 사건이 없습니다. 따라서 통과입니다."))
        let wholeStory = "밥을 먹으면서 영상을 봤어. 재밌었지만 일을 다 못 끝냈어."
        let prompt = DiaryReactionPrompt.make(story: wholeStory, interactions: ["손을 잡았다."])
        precondition(prompt.contains(wholeStory) && prompt.contains("손을 잡았다."))
        precondition(!prompt.contains("한 문장만 써줘"), "Do not regress the device-reproduced guardrail trigger")
        let gate = DiaryGenerationGate()
        let acquired = await gate.acquire()
        precondition(acquired)
        var waiting = false
        let cancelled = Task { @MainActor in
            waiting = true
            return await gate.acquire()
        }
        while !waiting { await Task.yield() }
        cancelled.cancel()
        let cancelledAcquired = await cancelled.value
        precondition(!cancelledAcquired)
        gate.release()

        let initial = await gate.acquire()
        precondition(initial)
        var started = 0
        var order: [Int] = []
        let second = Task { @MainActor in
            started += 1
            guard await gate.acquire() else { return }
            order.append(2)
            gate.release()
        }
        while started < 1 { await Task.yield() }
        let third = Task { @MainActor in
            started += 1
            guard await gate.acquire() else { return }
            order.append(3)
            gate.release()
        }
        while started < 2 { await Task.yield() }
        gate.release()
        await second.value
        await third.value
        precondition(order == [2, 3])
        let after = await gate.acquire()
        precondition(after)
        gate.release()
        print("PASS: recognition-fragment cleanup, exact-repeat deduplication, retained corrections, FIFO model queue and cancellation")
    }
}
