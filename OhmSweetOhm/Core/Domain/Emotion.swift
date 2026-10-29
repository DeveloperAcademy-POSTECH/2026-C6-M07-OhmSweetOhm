// Emotion.swift
// 앱에서 사용하는 감정 종류와 공통 반응 시간을 정의합니다.
// rawValue는 일부 감정의 ESP32 전송 코드이기도 하므로 순서나 숫자를 임의로 바꾸지 않습니다.
// modelName은 음성 리소스와 감정 데이터가 사용하는 문자열 이름입니다.

import Foundation

// Domain은 화면·통신 구현과 별개로 앱의 핵심 데이터와 규칙을 정의한다.
// 이 파일은 눈 표현, 감정 판단, 하드웨어 연결에서 공유하는 감정 종류를 관리한다.
/// 양파카의 감정 코드. 0~6과 10~11은 펌웨어 통신에도 사용한다.
enum Emotion: UInt8, CaseIterable, Sendable {
    case idle = 0
    case greeting = 1
    case happy = 2
    case surprised = 3
    case questioned = 4
    case disappointed = 5
    case angry = 6
    case closedUp = 7
    case expectation = 8
    case closedDownFast = 9
    case offerhand = 10
    case dizzy = 11
    case closedDownSlow = 12

    /// 감정 선택 UI의 표시 순서. 통신 코드 순서와는 별개다.
    nonisolated static var displayOrder: [Self] {
        [.idle, .greeting, .expectation, .happy, .questioned, .surprised,
         .disappointed, .angry, .offerhand, .dizzy, .closedDownFast, .closedDownSlow, .closedUp]
    }

    /// 눈을 감은 상태로 표현하는 감정인지 구분한다.
    nonisolated var isClosedExpression: Bool {
        self == .closedDownFast || self == .closedDownSlow || self == .closedUp
    }

    /// 감정 0~6, OfferHand 10, Dizzy 11을 전송한다. 눈 전용 표정은 전송하지 않는다.
    nonisolated var firmwareCode: UInt8? {
        if rawValue <= 6 || self == .offerhand || self == .dizzy {
            return rawValue
        }
        return nil
    }

    /// 감정 처리와 리소스에서 사용하는 이름. Swift case 이름과 다른 표기는 여기서 맞춘다.
    nonisolated var modelName: String {
        switch self {
        case .closedDownFast: "closed-down-fast"
        case .closedDownSlow: "closed-down-slow"
        case .closedUp: "closed-up"
        default: String(describing: self)
        }
    }
}


/// 감정 판단의 유효 시간과 호출 간격. 제한 시간 안이어도 발화가 수정되면 이전 결과는 폐기한다.
nonisolated enum EmotionTiming {
    /// 판단 결과를 현재 상황에 적용할 수 있는 최대 시간(초).
    static let decisionLifetime: TimeInterval = 8
    /// 일반 감정 판단 요청 사이의 최소 간격(초).
    static let minimumRequestInterval: TimeInterval = 1.5
    /// 연속 이야기를 듣는 동안 판단 요청 사이의 최소 간격(초).
    static let listeningRequestInterval: TimeInterval = 0.6
    /// 전사 내용의 앞부분을 안정된 구간으로 보기 위한 시간(초).
    static let listeningStability: TimeInterval = 0.12
}
