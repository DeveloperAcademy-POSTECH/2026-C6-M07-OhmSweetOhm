//
//  EarControlBLEManager.swift
//  EarControl
//
//  Created by chaem on 9/17/26.
//

import Foundation
import CoreBluetooth
import Combine

enum EarEmotionCommand: UInt8, CaseIterable, Identifiable {
    case idle = 0
    case greeting = 1
    case happy = 2
    case surprised = 3
    case questioned = 4
    case disappointed = 5
    case angry = 6

    var id: UInt8 {
        rawValue
    }

    var title: String {
        switch self {
        case .idle:
            return "기본"

        case .greeting:
            return "반가움"

        case .happy:
            return "행복"

        case .surprised:
            return "놀람"

        case .questioned:
            return "궁금"

        case .disappointed:
            return "실망"

        case .angry:
            return "화남"
        }
    }

    var systemImage: String {
        switch self {
        case .idle:
            return "circle"

        case .greeting:
            return "hand.wave"

        case .happy:
            return "face.smiling"

        case .surprised:
            return "exclamationmark"

        case .questioned:
            return "questionmark"

        case .disappointed:
            return "cloud.rain"

        case .angry:
            return "flame"
        }
    }
}

final class EarControlBLEManager: NSObject, ObservableObject {
    static let serviceUUID = CBUUID(
        string: "12345678-1234-1234-1234-1234567890AB"
    )

    // 펌웨어의 EMOTION_CHARACTERISTIC_UUID와 동일해야 합니다.
    static let emotionUUID = CBUUID(
        string: "12345678-1234-1234-1234-1234567890AC"
    )

    @Published private(set) var status =
        "Bluetooth 준비 중"

    @Published private(set) var isConnected =
        false

    @Published private(set) var lastSentEmotion:
        EarEmotionCommand?

    private var central: CBCentralManager!

    private var servoPeripheral: CBPeripheral?

    private var emotionCharacteristic:
        CBCharacteristic?
    
    private static let alignZeroCommand: UInt8 = 0xFF

    override init() {
        super.init()

        central = CBCentralManager(
            delegate: self,
            queue: .main
        )
    }
    
    func alignToZero() {
        guard
            isConnected,
            let peripheral = servoPeripheral,
            let characteristic = emotionCharacteristic
        else {
            status = "OhmServo가 연결되지 않았습니다"
            return
        }

        let data = Data([
            Self.alignZeroCommand
        ])

        let writeType: CBCharacteristicWriteType =
            characteristic.properties.contains(
                .writeWithoutResponse
            )
            ? .withoutResponse
            : .withResponse

        peripheral.writeValue(
            data,
            for: characteristic,
            type: writeType
        )

        lastSentEmotion = nil
        status = "연결됨 · 양쪽 귀 0도 정렬"
    }

    func scanAndConnect() {
        guard central.state == .poweredOn else {
            status = "Bluetooth를 켜주세요"
            return
        }

        central.stopScan()

        if let peripheral = servoPeripheral {
            central.cancelPeripheralConnection(
                peripheral
            )
        }

        servoPeripheral = nil
        emotionCharacteristic = nil

        isConnected = false
        lastSentEmotion = nil

        status = "OhmServo 검색 중..."

        central.scanForPeripherals(
            withServices: [Self.serviceUUID],
            options: [
                CBCentralManagerScanOptionAllowDuplicatesKey:
                    false
            ]
        )
    }

    func send(
        emotion: EarEmotionCommand
    ) {
        guard
            isConnected,
            let peripheral = servoPeripheral,
            let characteristic =
                emotionCharacteristic
        else {
            status = "OhmServo가 연결되지 않았습니다"
            return
        }

        // 감정 enum의 rawValue 한 바이트를 전송합니다.
        let data = Data([
            emotion.rawValue
        ])

        let writeType:
            CBCharacteristicWriteType =
            characteristic.properties.contains(
                .writeWithoutResponse
            )
            ? .withoutResponse
            : .withResponse

        peripheral.writeValue(
            data,
            for: characteristic,
            type: writeType
        )

        lastSentEmotion = emotion

        status =
            "연결됨 · \(emotion.title)"
    }
}

extension EarControlBLEManager:
    CBCentralManagerDelegate {

    func centralManagerDidUpdateState(
        _ central: CBCentralManager
    ) {
        switch central.state {
        case .poweredOn:
            scanAndConnect()

        case .poweredOff:
            status =
                "Bluetooth가 꺼져 있습니다"

        case .unauthorized:
            status =
                "Bluetooth 권한이 필요합니다"

        case .unsupported:
            status =
                "이 기기는 Bluetooth LE를 지원하지 않습니다"

        default:
            status =
                "Bluetooth 준비 중..."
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

        peripheral.discoverServices([
            Self.serviceUUID
        ])
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        status = "연결 실패 — 다시 검색합니다"

        scanAndConnect()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral:
            CBPeripheral,
        error: Error?
    ) {
        isConnected = false

        emotionCharacteristic = nil
        lastSentEmotion = nil

        status = "연결이 끊겼습니다"
    }
}

extension EarControlBLEManager:
    CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        guard
            error == nil,
            let service =
                peripheral.services?.first(
                    where: {
                        $0.uuid ==
                            Self.serviceUUID
                    }
                )
        else {
            status =
                "OhmServo 서비스를 찾지 못했습니다"
            return
        }

        peripheral.discoverCharacteristics(
            [Self.emotionUUID],
            for: service
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service:
            CBService,
        error: Error?
    ) {
        guard
            error == nil,
            let characteristic =
                service.characteristics?.first(
                    where: {
                        $0.uuid ==
                            Self.emotionUUID
                    }
                )
        else {
            status =
                "감정 제어 특성을 찾지 못했습니다"
            return
        }

        emotionCharacteristic =
            characteristic

        isConnected = true
        status = "연결됨"

        // 연결이 완료되면 자동으로 반기는 동작을 실행합니다.
        send(emotion: .greeting)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic:
            CBCharacteristic,
        error: Error?
    ) {
        if let error {
            status =
                "감정 전송 실패: \(error.localizedDescription)"
        }
    }
}
