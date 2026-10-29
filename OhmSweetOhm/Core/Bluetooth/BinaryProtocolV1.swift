import Foundation

enum BinaryProtocolV1 {
    static let version: UInt8 = 0x01

    private static let setEmotionMessageType: UInt8 = 0x01

    static func encodeSetEmotion(_ emotion: Emotion) -> Data? {
        guard let code = emotion.firmwareCode else { return nil }
        return Data([
            version,
            setEmotionMessageType,
            code
        ])
    }
}
