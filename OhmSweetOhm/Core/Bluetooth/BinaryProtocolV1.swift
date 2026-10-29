import Foundation

enum BinaryProtocolV1 {
    enum DeviceMessage: Equatable {
        case phoneAttachment(isAttached: Bool)
    }

    static let version: UInt8 = 0x01

    private static let setEmotionMessageType: UInt8 = 0x01
    private static let phoneAttachmentMessageType: UInt8 = 0x03

    static let requestPhoneAttachmentState = Data([
        version,
        phoneAttachmentMessageType
    ])

    static func encodeSetEmotion(_ emotion: Emotion) -> Data? {
        guard let code = emotion.firmwareCode else { return nil }
        return Data([
            version,
            setEmotionMessageType,
            code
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
