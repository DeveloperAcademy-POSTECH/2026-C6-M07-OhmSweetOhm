// BinaryProtocolV1.swift
// 앱의 감정·행동 값을 ESP32가 읽는 바이트 배열로 바꿉니다.
// 전송 순서는 버전 → 메시지 종류 → 감정/행동 코드입니다.
// 펌웨어가 지원하지 않는 감정은 nil을 반환하므로 전송 전에 확인해야 합니다.

import Foundation

enum BinaryProtocolV1 {
    static let version: UInt8 = 0x01

    private static let setEmotionMessageType: UInt8 = 0x01
    private static let setActionMessageType: UInt8 = 0x02

    static func encodeSetEmotion(_ emotion: Emotion) -> Data? {
        guard let code = emotion.firmwareCode else { return nil }
        return Data([
            version,
            setEmotionMessageType,
            code
        ])
    }

    static func encodeSetAction(_ action: CharacterAction) -> Data {
        Data([
            version,
            setActionMessageType,
            action.rawValue
        ])
    }
}
