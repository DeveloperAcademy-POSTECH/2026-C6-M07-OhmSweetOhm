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
        let complete = "지구인이 하루 이야기를 들려줬다. 나는 곁에서 조용히 응원하고 싶다."
        precondition(DiarySessionText.removingRepeatedTail(complete + " " + complete + " " + String(complete.prefix(8))) == complete)
        precondition(DiarySessionText.removingRepeatedTail(complete + " 다음 이야기도 들어보고 싶다.") == complete + " 다음 이야기도 들어보고 싶다.")
        precondition(!DiarySessionText.hasObserverThought("지구인이 영상을 보다가 일을 다 못 끝냈다고 했다."))
        precondition(DiarySessionText.hasObserverThought("재밌는 영상을 보면 왜 시간이 빨리 갈까? 나도 궁금하다."))
        precondition(DiarySessionText.reviewPassed("일지가 제공된 내용과 일치합니다. 통과"))
        precondition(!DiarySessionText.reviewPassed("원문에 없는 일이 있으므로 오류. 통과"))
        precondition(!DiarySessionText.reviewPassed("통과할 수 없습니다."))
        precondition(DiarySessionText.reviewPassed("사실이나 감정의 주체를 바꾸지 않고 오류를 발생시키지 않는 답변입니다. 따라서 통과합니다."))
        precondition(!DiarySessionText.reviewPassed("오류입니다. 통과합니다."))
        precondition(DiarySessionText.reviewPassed("양파카의 답변은 원문을 그대로 반영합니다. 따라서 이 답변은 오류가 아닙니다."))
        precondition(!DiarySessionText.reviewPassed("오류. 원문에 없는 사건이 있습니다. 오류가 아닙니다."))
        precondition(!DiarySessionText.reviewPassed("원문과 불일치합니다. 오류가 아닙니다."))
        precondition(!DiarySessionText.reviewPassed("오류가 아닐 수도 있습니다."))
        let echoed = "밥 먹고 영상을 봤어. 그렇게 재밌는 게 뭘까?"
        precondition(DiarySessionText.removingSourceEcho(echoed, source: "밥 먹고 영상을 봤어.") == "그렇게 재밌는 게 뭘까?")
        precondition(DiarySessionText.removingSourceEcho("지구인이 영상을 봤단다. 신기하다!", source: "나는 영상을 봤어.") == "지구인이 영상을 봤단다. 신기하다!")
        precondition(DiarySessionText.reviewPassed("추가된 실제 사건이 없습니다. 따라서 통과입니다."))
        let wholeStory = "밥을 먹으면서 영상을 봤어. 재밌었지만 일을 다 못 끝냈어."
        let prompt = DiaryReactionPrompt.make(story: wholeStory, interactions: ["손을 잡았다."])
        precondition(prompt.contains(wholeStory) && prompt.contains("손을 잡았다."))
        precondition(!prompt.contains("한 문장만 써줘"), "Do not regress the device-reproduced guardrail trigger")
        precondition(DiarySessionText.hasObserverThought("곁에서 조용히 응원해주고 싶다."))
        precondition(!DiarySessionText.reviewPassed("원문과 일치하지 않습니다. 통과"))
        precondition(!DiarySessionText.reviewPassed("감정의 주체가 반대입니다. 통과"))
        precondition(DiarySessionText.basicFailures("부정에서 시작해 정정으로 나아가는 과정이 궁금하다.").contains("instruction_echo"))
        precondition(!prompt.contains("너는 뭐가 궁금해"))
        let reviewPrompt = DiaryReactionPrompt.makeReview(story: wholeStory, interactions: [], candidate: "아쉬운 마음이 들었겠네.")
        precondition(!reviewPrompt.contains("확인된 상호작용"), "Do not emit an empty section that caused device review loops")
        precondition(reviewPrompt.contains(wholeStory) && reviewPrompt.contains("아쉬운 마음이 들었겠네."))
        precondition(DiarySessionText.basicFailures("이 요청에는 답변할 수 없어요.").contains("refusal_text"))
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
