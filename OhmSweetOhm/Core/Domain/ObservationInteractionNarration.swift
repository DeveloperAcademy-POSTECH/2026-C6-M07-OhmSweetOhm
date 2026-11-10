import Foundation

/// Reuses existing SeedSource/Emotion decisions. No speech reclassification or
/// inference from the last displayed face is performed here.
nonisolated enum ObservationInteractionNarration {
    static let frequentCount = 3

    struct Summary {
        let source: SeedSource
        let emotion: Emotion
        var count: Int
    }

    static func summaries(events: [SeedEvent]) -> [Summary] {
        var uniqueEvents: [SeedEvent] = []
        for event in events {
            if let index = uniqueEvents.firstIndex(where: { $0.eventID == event.eventID }) {
                uniqueEvents[index] = event
            } else {
                uniqueEvents.append(event)
            }
        }
        var result: [Summary] = []
        for event in uniqueEvents where event.source != .story {
            if let index = result.firstIndex(where: { $0.source == event.source && $0.emotion == event.emotion }) {
                result[index].count += 1
            } else {
                result.append(Summary(source: event.source, emotion: event.emotion, count: 1))
            }
        }
        return result
    }

    static func paragraphs(events: [SeedEvent], dizzyEvents: [ObservationDizzyEvent], variation: Int) -> [String] {
        var result = summaries(events: events).map { paragraph(for: $0, variation: variation) }
        var uniqueDizzy: [ObservationDizzyEvent] = []
        for event in dizzyEvents {
            if let index = uniqueDizzy.firstIndex(where: { $0.id == event.id }) {
                uniqueDizzy[index] = event
            } else {
                uniqueDizzy.append(event)
            }
        }
        for emotion in Emotion.allCases {
            let count = uniqueDizzy.filter { $0.emotion == emotion }.count
            guard count > 0 else { continue }
            if emotion == .dizzy {
                result.append(count >= frequentCount
                    ? choose(["아, 오늘 너무 어지러웠다.", "오늘 자꾸 흔들려서 어지러웠다. 조금 쉬고 싶다.", "오늘은 여러 번 어지러웠다. 이제 가만히 쉬고 싶다."], variation)
                    : "흔들려서 어지러웠다. 잠깐 쉬고 싶다.")
            } else {
                result.append(join("오늘 기기가 \(count >= frequentCount ? "여러 번 " : "")흔들렸다.", feeling(emotion, variation)))
            }
        }
        return result
    }

    static func title(for source: SeedSource) -> String {
        switch source {
        case .story: "이야기"
        case .nameCall: "이름 부르기"
        case .offerHand: "손 놀이"
        case .wink: "윙크"
        case .fist: "주먹"
        }
    }

    static func emotionTitle(_ emotion: Emotion) -> String {
        switch emotion {
        case .happy: "행복"
        case .angry: "화남"
        case .disappointed: "속상함"
        case .surprised: "놀람"
        case .questioned: "궁금함"
        case .expectation: "기대"
        case .greeting: "반가움"
        case .dizzy: "어지러움"
        case .idle, .closedUp, .closedDownFast, .closedDownSlow: "차분함"
        }
    }

    private static func paragraph(for summary: Summary, variation: Int) -> String {
        let frequent = summary.count >= frequentCount
        let emotion = summary.emotion
        switch summary.source {
        case .nameCall:
            if emotion == .happy {
                return frequent
                    ? choose(["오늘 내 이름을 많이 불러줘서 행복했다.", "오늘 내 이름을 자주 불러줬다. 난 내 이름 불리는 게 좋다.", "내 이름을 여러 번 불러줬다. 불러줄 때마다 즐거웠다."], variation)
                    : choose(["오늘 내 이름을 불러줘서 좋았다.", "내 이름을 불러줬다. 기분이 좋아졌다.", "내 이름을 불러줘서 행복했다."], variation)
            }
            return join("오늘 내 이름을 \(frequent ? "여러 번 " : "")불렀다.", feeling(emotion, variation))
        case .offerHand:
            let action = frequent ? "오늘 손 놀이를 여러 번 했다." : "손을 내밀며 같이 놀았다."
            return join(action, emotion == .happy ? "손 놀이를 하니 재미있었다." : feeling(emotion, variation))
        case .wink:
            return join(frequent ? "오늘 윙크를 여러 번 했다!" : "나 오늘 윙크했다!", feeling(emotion, variation))
        case .fist:
            if emotion == .angry {
                return frequent
                    ? choose(["오늘 자꾸 나를 때려서 기분이 나빴다!", "오늘 주먹을 여러 번 휘둘러서 화가 났다!", "오늘은 자꾸 나를 때렸다. 기분이 나빴다!"], variation)
                    : "나를 향해 주먹을 휘둘러서 기분이 나빴다!"
            }
            return join(frequent ? "오늘 나를 향해 주먹을 여러 번 휘둘렀다." : "나를 향해 주먹을 휘둘렀다.", feeling(emotion, variation))
        case .story:
            return "" // Story reactions never become the pet's own interaction.
        }
    }

    private static func feeling(_ emotion: Emotion, _ variation: Int) -> String {
        switch emotion {
        case .happy: choose(["기분이 좋았다.", "즐거웠다.", "행복했다."], variation)
        case .angry: "그때는 기분이 나빴다."
        case .disappointed: "조금 속상했다."
        case .surprised: "깜짝 놀랐다."
        case .questioned: "무슨 뜻인지 궁금했다."
        case .expectation: "다음에는 어떨지 기대됐다."
        case .greeting: "반가웠다."
        case .dizzy: "어지러웠다."
        case .idle, .closedUp, .closedDownFast, .closedDownSlow: ""
        }
    }

    private static func choose(_ options: [String], _ variation: Int) -> String {
        options[((variation % options.count) + options.count) % options.count]
    }

    private static func join(_ action: String, _ emotion: String) -> String {
        emotion.isEmpty ? action : action + " " + emotion
    }
}
