@preconcurrency import CoreBluetooth
import Foundation

enum OSOBluetoothGATT {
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
