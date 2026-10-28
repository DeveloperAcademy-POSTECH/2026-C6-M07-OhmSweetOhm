import CoreBluetooth

@main
struct BluetoothServiceChecks {
    static func main() {
        let legacy = CBMutableService(type: CBUUID(string: "7f5a0001-7c3e-4a62-9b1a-123456789001"), primary: true)
        let modern = CBMutableService(type: OSOBluetoothGATT.serviceUUID, primary: true)
        let unrelated = CBMutableService(type: CBUUID(string: "180F"), primary: true)
        precondition(OSOBluetoothGATT.preferredService(in: []) == nil)
        precondition(OSOBluetoothGATT.preferredService(in: [unrelated]) == nil)
        precondition(OSOBluetoothGATT.preferredService(in: [unrelated, legacy]) === legacy)
        precondition(OSOBluetoothGATT.preferredService(in: [legacy, modern]) === modern)
        precondition(OSOBluetoothGATT.preferredService(in: [modern, legacy]) === modern)
        precondition(OSOBluetoothGATT.legacySnackCharacteristicUUID == CBUUID(string: "7f5a0002-7c3e-4a62-9b1a-123456789001"))
        print("PASS: old NFC service accepted, modern preferred, unrelated BLE services rejected")
    }
}
