import Foundation

enum OSOBinaryProtocolV1 {
    static let version: UInt8 = 0x01

    private static let setEmotionMessageType: UInt8 = 0x01

    static func encodeSetEmotion(_ emotion: OSOEmotion) -> Data {
        Data([
            version,
            setEmotionMessageType,
            emotion.rawValue
        ])
    }
}
