// CharacterAction.swift
// 감정과 별개로 실행하는 캐릭터 행동과 행동별 눈 표현을 정의합니다.

import Foundation

/// ESP32의 CharacterAction 값과 일치하는 독립 행동 코드입니다.
enum CharacterAction: UInt8, CaseIterable, Sendable {
    case offerHand = 10
    case dizzy = 11
    case nod = 12
    // Team-confirmed showcase action code.
    case dance = 13
    case walk = 14

    /// 행동과 같은 semantic commit 시점에 표시할 기존 눈 표정입니다.
    nonisolated var eyeEmotion: Emotion {
        switch self {
        case .offerHand: .idle
        case .dizzy: .dizzy
        case .nod: .closedDownFast
        case .dance: .happy
        case .walk: .idle
        }
    }
}

/// 트리거가 눈과 하드웨어에 하나의 표현을 요청할 때 사용하는 공통 타입입니다.
enum CharacterExpressionRequest: Equatable, Sendable {
    case emotion(Emotion)
    case action(CharacterAction)

    nonisolated var eyeEmotion: Emotion {
        switch self {
        case let .emotion(emotion): emotion
        case let .action(action): action.eyeEmotion
        }
    }
}
