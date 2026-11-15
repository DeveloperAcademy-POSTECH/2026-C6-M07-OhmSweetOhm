import CoreBluetooth

@main
struct BluetoothServiceChecks {
    static func main() {
        precondition(BluetoothGATT.isPreferredDeviceName("OhmSweetOhm-BLE-TEST"))
        precondition(BluetoothGATT.isPreferredDeviceName("OhmSweethOhm-BLE-TEST"))
        precondition(BluetoothGATT.isPreferredDeviceName("  ohmsweetohm-ble-test\n"))
        precondition(!BluetoothGATT.isPreferredDeviceName(nil))
        precondition(!BluetoothGATT.isPreferredDeviceName(""))
        precondition(!BluetoothGATT.isPreferredDeviceName("OhmSweetOhm-BLE-TEST-OTHER"))
        precondition(!BluetoothGATT.isPreferredDeviceName("Unrelated device"))
        let legacy = CBMutableService(type: CBUUID(string: "7f5a0001-7c3e-4a62-9b1a-123456789001"), primary: true)
        let modern = CBMutableService(type: BluetoothGATT.serviceUUID, primary: true)
        let unrelated = CBMutableService(type: CBUUID(string: "180F"), primary: true)
        precondition(BluetoothGATT.preferredService(in: []) == nil)
        precondition(BluetoothGATT.preferredService(in: [unrelated]) == nil)
        precondition(BluetoothGATT.preferredService(in: [unrelated, legacy]) === legacy)
        precondition(BluetoothGATT.preferredService(in: [legacy, modern]) === modern)
        precondition(BluetoothGATT.preferredService(in: [modern, legacy]) === modern)
        precondition(BluetoothGATT.legacySnackCharacteristicUUID == CBUUID(string: "7f5a0002-7c3e-4a62-9b1a-123456789001"))
        print("PASS: old NFC service accepted, modern preferred, unrelated BLE services rejected")
    }
}
