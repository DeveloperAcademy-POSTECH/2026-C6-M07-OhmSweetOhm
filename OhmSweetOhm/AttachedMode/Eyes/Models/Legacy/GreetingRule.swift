// GreetingRule.swift
// 손 흔들기와 인사말을 시간 안에 짝짓는 이전 방식의 인사 규칙입니다.
// 현재 화면은 말만으로 인사하며, 이 파일의 인사 키워드 개수 계산은 음성 인식에서도 사용합니다.
// 손 흔들기 규칙과 현재 화면의 말 중심 반응 경로를 혼동하지 않도록 합니다.

import Foundation
import CoreGraphics

/// Both a horizontal wave and a fresh greeting utterance are required.
nonisolated struct GreetingRule {
    private struct Sample { let point: CGPoint; let time: TimeInterval }
    private var samples: [Sample] = []
    private var lastWave: TimeInterval?
    var latestWaveTime: TimeInterval? { lastWave }
    private var lastWord: TimeInterval?
    private var lastGreeting: TimeInterval?
    static let pairingInterval: TimeInterval = 4
    private static let toleratedHandGap: TimeInterval = 0.65

    mutating func receiveHand(_ point: CGPoint?, at time: TimeInterval) -> Bool {
        guard let point else {
            if let last = samples.last, time - last.time > Self.toleratedHandGap { samples.removeAll() }
            return false
        }
        if let last = samples.last, time - last.time > Self.toleratedHandGap { samples.removeAll() }
        samples.append(Sample(point: point, time: time))
        samples.removeAll { time - $0.time > 2.4 }
        if isHorizontalWave {
            lastWave = time
            samples.removeAll()
        }
        return consumeGreeting(at: time)
    }

    mutating func receiveGreetingWord(at time: TimeInterval, observedAt: TimeInterval? = nil) -> Bool {
        lastWord = time
        return consumeGreeting(at: observedAt ?? time)
    }

    mutating func resetHand() { samples.removeAll(); lastWave = nil }
    mutating func reset() { self = GreetingRule() }

    func status(at time: TimeInterval) -> String {
        if let lastGreeting, time - lastGreeting < 1 { return "인사 감지 · Greeting 실행" }
        let wave = lastWave.map { time - $0 <= Self.pairingInterval } ?? false
        let word = lastWord.map { time - $0 <= Self.pairingInterval } ?? false
        if wave { return "손 흔들기 감지 · 인사말 대기" }
        if word { return "인사말 감지 · 손 흔들기 대기" }
        return "손 흔들기 + 인사말 대기"
    }

    static func keywordCount(in text: String) -> Int {
        // Match Korean greetings in a sentence, but not "하이킹" or English "high".
        let pattern = "안녕|반가워(?=$|[\\s\\p{P}])|하이(?:요)?(?=$|[\\s\\p{P}])|헬로(?=$|[\\s\\p{P}])|(?<![a-z])(?:hello|hi|hey)(?![a-z])"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return 0 }
        return expression.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private var isHorizontalWave: Bool {
        guard let first = samples.first, let last = samples.last,
              last.time - first.time >= 0.16 else { return false }
        let xs = samples.map { $0.point.x }
        let ys = samples.map { $0.point.y }
        let spanX = (xs.max() ?? 0) - (xs.min() ?? 0)
        let spanY = (ys.max() ?? 0) - (ys.min() ?? 0)
        guard spanX >= 0.07, spanY <= max(0.14, spanX * 1.15) else { return false }

        var extreme = first.point.x
        var direction = 0
        var reversals = 0
        var horizontalTravel: CGFloat = 0
        var previousX = first.point.x
        for sample in samples.dropFirst() {
            let x = sample.point.x
            horizontalTravel += abs(x - previousX)
            previousX = x
            if direction == 0 {
                if abs(x - extreme) >= 0.025 {
                    direction = x > extreme ? 1 : -1
                    extreme = x
                }
            } else if direction > 0 {
                if x > extreme { extreme = x }
                else if extreme - x >= 0.025 {
                    reversals += 1; direction = -1; extreme = x
                }
            } else {
                if x < extreme { extreme = x }
                else if x - extreme >= 0.025 {
                    reversals += 1; direction = 1; extreme = x
                }
            }
        }
        return reversals >= 1 && horizontalTravel >= 0.12
    }

    private mutating func consumeGreeting(at time: TimeInterval) -> Bool {
        guard let wave = lastWave, let word = lastWord,
              abs(wave - word) <= Self.pairingInterval,
              time - wave <= Self.pairingInterval,
              time - word <= Self.pairingInterval else { return false }
        // Consume both signals even during cooldown; they cannot become a delayed
        // greeting after a previous animation has finished.
        lastWave = nil
        lastWord = nil
        guard lastGreeting.map({ time - $0 >= 4 }) ?? true else { return false }
        lastGreeting = time
        return true
    }
}
