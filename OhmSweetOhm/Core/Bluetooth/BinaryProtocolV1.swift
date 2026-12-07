// BinaryProtocolV1.swift
// 앱의 감정·행동 명령과 ESP32의 휴대폰 부착 상태 메시지를 처리합니다.

import Foundation

enum BinaryProtocolV1 {
    enum DeviceMessage: Equatable {
        case phoneAttachment(isAttached: Bool)
    }

    static let version: UInt8 = 0x01

    private static let setEmotionMessageType: UInt8 = 0x01
    private static let setActionMessageType: UInt8 = 0x02
    private static let phoneAttachmentMessageType: UInt8 = 0x03

    static let requestPhoneAttachmentState = Data([
        version,
        phoneAttachmentMessageType
    ])

    /// UI emotion selections and explicit actions share the firmware command path.
    /// Dizzy has an eye emotion, but v1 firmware accepts it only as action 11.
    static func encodeExpression(_ request: CharacterExpressionRequest) -> Data? {
        switch request {
        case .emotion(.dizzy): encodeSetAction(.dizzy)
        case let .emotion(emotion): encodeSetEmotion(emotion)
        case let .action(action): encodeSetAction(action)
        }
    }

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

    static func decodeDeviceMessage(_ data: Data) -> DeviceMessage? {
        guard data.count == 3,
              data[data.startIndex] == version,
              data[data.startIndex + 1] == phoneAttachmentMessageType else {
            return nil
        }

        switch data[data.startIndex + 2] {
        case 0x00:
            return .phoneAttachment(isAttached: false)
        case 0x01:
            return .phoneAttachment(isAttached: true)
        default:
            return nil
        }
    }
}