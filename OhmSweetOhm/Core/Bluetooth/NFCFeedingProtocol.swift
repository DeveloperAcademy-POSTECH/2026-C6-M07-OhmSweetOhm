import Foundation

/// v1 NFC extension. UInt32 fields are big endian; packets fit the default BLE MTU.
nonisolated enum NFCFeedingProtocol {
    static let carrotUIDs: Set<Data> = [
        Data([0x04, 0xDD, 0x95, 0x82, 0x49, 0x24, 0x90]),
        Data([0x04, 0xDC, 0x93, 0x82, 0x49, 0x24, 0x90]),
        Data([0x04, 0xDC, 0x98, 0x82, 0x49, 0x24, 0x90])
    ]
    enum Message: Equatable {
        case tag(sequence: UInt32, uid: Data)
        case acknowledgement(sequence: UInt32, accepted: Bool)
    }
    static func sequenceBytes(_ sequence: UInt32) -> [UInt8] {
        [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: sequence >> $0) }
    }
    static func decode(_ data: Data) -> Message? {
        let b = Array(data)
        guard b.count >= 6, b[0] == 1 else { return nil }
        let sequence = b[2..<6].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        if b.count == 13, b[1] == 0x20 {
            let uid = Data(b[6..<13])
            guard carrotUIDs.contains(uid) else { return nil }
            return .tag(sequence: sequence, uid: uid)
        }
        if b.count == 7, b[1] == 0x22, b[6] <= 1 {
            return .acknowledgement(sequence: sequence, accepted: b[6] == 1)
        }
        return nil
    }
    static func feed(sequence: UInt32, emotion: Emotion) -> Data? {
        // Keep the stored emotion for the eyes. The body's existing codes support
        // expectation via happy; eye-only expressions use the happy feeding motion.
        let bodyEmotion = emotion.firmwareCode ?? Emotion.happy.rawValue
        return Data([1, 0x21] + sequenceBytes(sequence) + [bodyEmotion])
    }
}
