// HardwareSnackEvent.swift
// ESP32의 당근 알림을 해석하고 중복 이벤트를 걸러냅니다.
// 현재 형식은 13바이트 번호 패킷이며, 예전 CARROT 문자열도 지원합니다.
// 번호 패킷은 최근 256개 번호를 기억하고, 예전 형식은 1초 안의 반복을 무시합니다. 연결이 바뀌면 기록을 초기화합니다.

import Foundation

/// Restores the previous PN532 event payload. GATT and PING/READY stay unchanged.
nonisolated enum SnackPacket: Equatable {
    case carrot(sequence: UInt32?)

    static func decode(_ data: Data) -> Self? {
        if data == Data("CARROT".utf8) { return .carrot(sequence: nil) }
        guard data.count == 13, let text = String(data: data, encoding: .utf8) else { return nil }
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        // 개수를 먼저 확인해야 아래에서 fields[0], fields[1], fields[2]에 안전하게 접근합니다.
        guard fields.count == 3 else { return nil }
        guard fields[0] == "01" else { return nil }
        guard fields[1] == "H" || fields[1] == "C" else { return nil }

        let sequenceText = fields[2]
        guard sequenceText.count == 8 else { return nil }
        for character in sequenceText {
            if !character.isASCII || !character.isHexDigit {
                return nil
            }
        }
        guard let sequence = UInt32(sequenceText, radix: 16) else { return nil }
        return .carrot(sequence: sequence)
    }
}

nonisolated struct CarrotSignal: Identifiable, Equatable, Sendable {
    let id: UUID
    let sequence: UInt32?
}

/// One connection owns sequence IDs. Notifications are live events, never replayed on rotation.
nonisolated struct SnackEventGate {
    private var seen: Set<UInt32> = []
    private var order: [UInt32] = []
    private var lastLegacyAt: TimeInterval?

    mutating func accept(_ data: Data, at uptime: TimeInterval) -> CarrotSignal? {
        guard let packet = SnackPacket.decode(data), uptime.isFinite else { return nil }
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
            return CarrotSignal(id: UUID(), sequence: sequence)
        }
    }

    mutating func reset() { self = Self() }
}
