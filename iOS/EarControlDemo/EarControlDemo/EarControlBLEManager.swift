//
//  EarControlBLEManager.swift
//  EarControl
//
//  Created by chaem on 9/17/26.
//

import Foundation
import CoreBluetooth
import Combine

final class EarControlBLEManager: NSObject, ObservableObject {
    private enum Command: UInt8 {
        case delayGesture = 181
        case nonBlockingGesture = 182
    }

    static let serviceUUID = CBUUID(
        string: "12345678-1234-1234-1234-1234567890AB"
    )

    static let angleUUID = CBUUID(
        string: "12345678-1234-1234-1234-1234567890AC"
    )

    @Published private(set) var status = "Bluetooth 준비 중"
    @Published private(set) var isConnected = false

    private var central: CBCentralManager!
    private var servoPeripheral: CBPeripheral?
    private var angleCharacteristic: CBCharacteristic?

    private var pendingAngle: UInt8?
    private var lastSendTime = Date.distantPast
    private var scheduledSend: DispatchWorkItem?

    override init() {
        super.init()

        central = CBCentralManager(
            delegate: self,
            queue: .main
        )
    }

    func scanAndConnect() {
        guard central.state == .poweredOn else {
            status = "Bluetooth를 켜주세요"
            return
        }

        if let peripheral = servoPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }

        servoPeripheral = nil
        angleCharacteristic = nil
        isConnected = false

        status = "OhmServo 검색 중..."

        central.scanForPeripherals(
            withServices: [Self.serviceUUID],
            options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: false
            ]
        )
    }

    func send(angle: UInt8) {
        pendingAngle = angle

        guard isConnected, angleCharacteristic != nil else {
            return
        }

        let elapsed = Date().timeIntervalSince(lastSendTime)
        let minimumInterval = 0.05 // 50ms

        if elapsed >= minimumInterval {
            flushPendingAngle()
            return
        }

        guard scheduledSend == nil else {
            return
        }

        let work = DispatchWorkItem { [weak self] in
            self?.flushPendingAngle()
        }

        scheduledSend = work

        DispatchQueue.main.asyncAfter(
            deadline: .now() + (minimumInterval - elapsed),
            execute: work
        )
    }

    func playDelayGesture() {
        send(
            command: .delayGesture,
            statusText: "delay() 방식 실행 중"
        )
    }

    func playNonBlockingGesture() {
        send(
            command: .nonBlockingGesture,
            statusText: "updateEarMotion() 방식 실행 중"
        )
    }

    private func send(command: Command, statusText: String) {
        guard
            isConnected,
            let characteristic = angleCharacteristic,
            let peripheral = servoPeripheral
        else {
            status = "먼저 OhmServo를 연결해주세요"
            return
        }

        pendingAngle = nil
        scheduledSend?.cancel()
        scheduledSend = nil

        let writeType: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse

        peripheral.writeValue(
            Data([command.rawValue]),
            for: characteristic,
            type: writeType
        )

        status = statusText
    }

    private func flushPendingAngle() {
        scheduledSend = nil

        guard
            isConnected,
            let characteristic = angleCharacteristic,
            let angle = pendingAngle,
            let peripheral = servoPeripheral
        else {
            return
        }

        pendingAngle = nil
        lastSendTime = Date()

        let data = Data([angle])

        let writeType: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse

        peripheral.writeValue(
            data,
            for: characteristic,
            type: writeType
        )

        status = "연결됨 · \(angle)°"
    }
}

extension EarControlBLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            scanAndConnect()

        case .poweredOff:
            status = "Bluetooth가 꺼져 있습니다"

        case .unauthorized:
            status = "Bluetooth 권한이 필요합니다"

        case .unsupported:
            status = "이 기기에서는 Bluetooth LE를 지원하지 않습니다"

        default:
            status = "Bluetooth 준비 중..."
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        central.stopScan()

        servoPeripheral = peripheral
        peripheral.delegate = self

        status = "OhmServo 연결 중..."
        central.connect(peripheral)
    }

    func centralManager(
        _ central: CBCentralManager,
        didConnect peripheral: CBPeripheral
    ) {
        status = "서비스 확인 중..."
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        status = "연결 실패 — 다시 검색합니다"
        scanAndConnect()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        angleCharacteristic = nil
        status = "연결이 끊겼습니다"
    }
}

extension EarControlBLEManager: CBPeripheralDelegate {
    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        guard
            error == nil,
            let service = peripheral.services?.first(
                where: { $0.uuid == Self.serviceUUID }
            )
        else {
            status = "OhmServo 서비스를 찾지 못했습니다"
            return
        }

        peripheral.discoverCharacteristics(
            [Self.angleUUID],
            for: service
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard
            error == nil,
            let characteristic = service.characteristics?.first(
                where: { $0.uuid == Self.angleUUID }
            )
        else {
            status = "각도 제어 특성을 찾지 못했습니다"
            return
        }

        angleCharacteristic = characteristic
        isConnected = true
        status = "연결됨 · 90°"

        send(angle: 90)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if error != nil {
            status = "각도 전송 실패"
        }
    }
}
