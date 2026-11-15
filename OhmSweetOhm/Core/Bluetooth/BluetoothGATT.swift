// BluetoothGATT.swift
// 앱과 ESP32가 공유하는 BLE 서비스·통신 채널 UUID와 연결 제한 시간을 모읍니다.
// 현재 서비스와 예전 NFC 전용 서비스를 구분하며, 둘 다 있으면 현재 서비스를 우선합니다.
// UUID와 PING/READY 바이트는 펌웨어와 맞아야 하므로 이름 정리 때문에 값을 바꾸지 않습니다.

@preconcurrency import CoreBluetooth
import Foundation

enum BluetoothGATT {
    static let preferredDeviceName = "OhmSweetOhm-BLE-TEST"

    static func isPreferredDeviceName(_ name: String?) -> Bool {
        guard let name else { return false }
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return [preferredDeviceName.lowercased(), "ohmsweethohm-ble-test"].contains(normalized)
    }

    // Original PN532SnackBLE (OsO_Yangpaca): NFC Notify only, no Command/PING.
    static let legacySnackServiceUUID = CBUUID(string: "7F5A0001-7C3E-4A62-9B1A-123456789001")
    static let legacySnackCharacteristicUUID = CBUUID(string: "7F5A0002-7C3E-4A62-9B1A-123456789001")
    static let serviceUUID = CBUUID(
        string: "B04A2E8E-0E96-4CD7-BB02-B6ED09BED1D5"
    )
    static let commandCharacteristicUUID = CBUUID(
        string: "26F472AC-B01E-4525-8FB4-79E6A39CECDE"
    )
    static let deviceMessageCharacteristicUUID = CBUUID(
        string: "25573411-81E9-42DF-B49E-8BBE2759C73F"
    )

    static func preferredService(in services: [CBService]) -> CBService? {
        services.first { $0.uuid == serviceUUID }
            ?? services.first { $0.uuid == legacySnackServiceUUID }
    }

    static let ping = Data([0x50, 0x49, 0x4E, 0x47])
    static let ready = Data([0x52, 0x45, 0x41, 0x44, 0x59])

    static let scanTimeout: Duration = .seconds(10)
    static let setupTimeout: Duration = .seconds(5)
    static let reconnectDelay: Duration = .seconds(1)
    static let maximumDirectReconnectAttempts = 2

    enum StorageKey {
        static let peripheralIdentifier = "oso.ble.peripheral-identifier"
        static let peripheralName = "oso.ble.peripheral-name"
    }
}
