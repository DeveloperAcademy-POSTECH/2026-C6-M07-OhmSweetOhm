import Foundation

/// Restores the previous PN532 event payload. GATT and PING/READY stay unchanged.
nonisolated enum OSOSnackPacket: Equatable {
    case carrot(sequence: UInt32?)

    static func decode(_ data: Data) -> Self? {
        if data == Data("CARROT".utf8) { return .carrot(sequence: nil) }
        guard data.count == 13, let text = String(data: data, encoding: .utf8) else { return nil }
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0] == "01", (fields[1] == "H" || fields[1] == "C"),
              fields[2].count == 8,
              fields[2].allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let sequence = UInt32(fields[2], radix: 16) else { return nil }
        return .carrot(sequence: sequence)
    }
}

nonisolated struct OSOCarrotSignal: Identifiable, Equatable, Sendable {
    let id: UUID
    let sequence: UInt32?
}

/// One connection owns sequence IDs. Notifications are live events, never replayed on rotation.
nonisolated struct OSOSnackEventGate {
    private var seen: Set<UInt32> = []
    private var order: [UInt32] = []
    private var lastLegacyAt: TimeInterval?

    mutating func accept(_ data: Data, at uptime: TimeInterval) -> OSOCarrotSignal? {
        guard let packet = OSOSnackPacket.decode(data), uptime.isFinite else { return nil }
        switch packet {
        case .carrot(let sequence):
            if let sequence {
                guard seen.insert(sequence).inserted else { return nil }
                order.append(sequence)
                if order.count > 256 { seen.remove(order.removeFirst()) }
            } else {
                // Legacy CARROT has no event ID; the reader must also suppress held tags.
                if let lastLegacyAt, uptime - lastLegacyAt < 1 { return nil }
                lastLegacyAt = uptime
            }
            return OSOCarrotSignal(id: UUID(), sequence: sequence)
        }
    }

    mutating func reset() { self = Self() }
}
