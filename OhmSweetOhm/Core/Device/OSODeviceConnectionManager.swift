import Combine
@preconcurrency import CoreBluetooth
import Foundation

enum OSOBluetoothConfiguration {
    static let prototypeAdvertisingName = "TILT-BLE-TEST"
    static let accessoryServiceUUIDString = "B04A2E8E-0E96-4CD7-BB02-B6ED09BED1D5"
    static let commandCharacteristicUUIDString = "26F472AC-B01E-4525-8FB4-79E6A39CECDE"
    static let deviceMessageCharacteristicUUIDString = "25573411-81E9-42DF-B49E-8BBE2759C73F"

    static let accessoryServiceUUID = CBUUID(string: accessoryServiceUUIDString)
    static let commandCharacteristicUUID = CBUUID(string: commandCharacteristicUUIDString)
    static let deviceMessageCharacteristicUUID = CBUUID(
        string: deviceMessageCharacteristicUUIDString
    )

    static let pingPayload = Data("PING".utf8)
    static let readyPayload = Data("READY".utf8)
    static let reconnectGracePeriod: Duration = .seconds(3)
    static let handshakeTimeout: Duration = .seconds(5)
}

struct OSODiscoveredBluetoothDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
    let advertisedServiceUUIDs: [String]
    let isConnectable: Bool

    var isPrototype: Bool {
        name.caseInsensitiveCompare(OSOBluetoothConfiguration.prototypeAdvertisingName)
            == .orderedSame
    }
}

@MainActor
final class OSODeviceConnectionManager: NSObject, ObservableObject {
    enum ConnectionState: Equatable {
        case idle
        case bluetoothUnavailable
        case searching
        case connecting(deviceName: String)
        case connected(deviceName: String)
        case reconnecting(deviceName: String)

        var deviceName: String? {
            switch self {
            case let .connecting(deviceName),
                 let .connected(deviceName),
                 let .reconnecting(deviceName):
                deviceName
            case .idle, .bluetoothUnavailable, .searching:
                nil
            }
        }
    }

    @Published private(set) var state: ConnectionState = .idle
    @Published private(set) var hasConfiguredAccessory = false
    @Published private(set) var discoveredDevices: [OSODiscoveredBluetoothDevice] = []
    @Published private(set) var isPresentingDeviceScanner = false
    @Published var connectionErrorMessage: String?

    var isConnected: Bool {
        switch state {
        case .connected, .reconnecting:
            true
        case .idle, .bluetoothUnavailable, .searching, .connecting:
            false
        }
    }

    var statusText: String {
        switch state {
        case .idle:
            hasConfiguredAccessory ? "피지컬 디바이스 연결 안 됨" : "피지컬 디바이스를 연결해 주세요"
        case .bluetoothUnavailable:
            "Bluetooth를 켜주세요"
        case .searching:
            isPresentingDeviceScanner ? "주변 BLE 기기 찾는 중" : "등록된 디바이스 찾는 중"
        case let .connecting(deviceName):
            "\(deviceName) 연결 확인 중"
        case let .connected(deviceName):
            "\(deviceName) 연결됨"
        case let .reconnecting(deviceName):
            "\(deviceName) 재연결 중"
        }
    }

    var showsActivity: Bool {
        switch state {
        case .searching, .connecting, .reconnecting:
            true
        case .idle, .bluetoothUnavailable, .connected:
            false
        }
    }

    var canSimulateConnection: Bool {
#if DEBUG
        true
#else
        false
#endif
    }

    private enum StorageKey {
        static let selectedAccessoryIdentifier = "oso.selected-accessory-identifier"
        static let selectedAccessoryName = "oso.selected-accessory-name"
    }

    private var centralManager: CBCentralManager?
    private var targetPeripheral: CBPeripheral?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var selectedAccessoryIdentifier: UUID?
    private var selectedAccessoryName = OSOBluetoothConfiguration.prototypeAdvertisingName
    private var reconnectTask: Task<Void, Never>?
    private var handshakeTask: Task<Void, Never>?
    private var commandCharacteristic: CBCharacteristic?
    private var deviceMessageCharacteristic: CBCharacteristic?
    private var hasSentPing = false
    private var hasStarted = false
    private var isIntentionalDisconnect = false
    private var shouldReconnectAutomatically = false

    override init() {
        super.init()

        if let storedIdentifier = UserDefaults.standard.string(
            forKey: StorageKey.selectedAccessoryIdentifier
        ) {
            selectedAccessoryIdentifier = UUID(uuidString: storedIdentifier)
        }

        if let storedName = UserDefaults.standard.string(forKey: StorageKey.selectedAccessoryName) {
            selectedAccessoryName = storedName
        }

        hasConfiguredAccessory = selectedAccessoryIdentifier != nil
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        guard selectedAccessoryIdentifier != nil else { return }
        shouldReconnectAutomatically = true
        prepareCentralManagerAndConnect()
    }

    func presentDeviceScanner() {
        connectionErrorMessage = nil
        shouldReconnectAutomatically = false
        isPresentingDeviceScanner = true
        discoveredDevices = []
        discoveredPeripherals = [:]
        centralManager?.stopScan()

        if centralManager == nil {
            centralManager = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: true]
            )
        } else {
            beginDeviceDiscoveryIfPossible()
        }
    }

    func restartDeviceDiscovery() {
        guard isPresentingDeviceScanner else { return }
        discoveredDevices = []
        discoveredPeripherals = [:]
        centralManager?.stopScan()
        beginDeviceDiscoveryIfPossible()
    }

    func dismissDeviceScanner() {
        isPresentingDeviceScanner = false
        centralManager?.stopScan()

        if case .searching = state {
            state = .idle
        }
    }

    func selectDevice(_ device: OSODiscoveredBluetoothDevice) {
        guard device.isConnectable,
              let peripheral = discoveredPeripherals[device.id] else {
            return
        }

        isPresentingDeviceScanner = false
        centralManager?.stopScan()
        selectedAccessoryIdentifier = device.id
        selectedAccessoryName = device.name
        hasConfiguredAccessory = true
        shouldReconnectAutomatically = true
        UserDefaults.standard.set(
            device.id.uuidString,
            forKey: StorageKey.selectedAccessoryIdentifier
        )
        UserDefaults.standard.set(device.name, forKey: StorageKey.selectedAccessoryName)
        connect(to: peripheral)
    }

    func connectConfiguredAccessory() {
        guard selectedAccessoryIdentifier != nil else {
            presentDeviceScanner()
            return
        }

        shouldReconnectAutomatically = true
        prepareCentralManagerAndConnect()
    }

    func disconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        resetHandshakeState()
        centralManager?.stopScan()
        isPresentingDeviceScanner = false
        isIntentionalDisconnect = true
        shouldReconnectAutomatically = false
        state = .idle

        if let targetPeripheral {
            centralManager?.cancelPeripheralConnection(targetPeripheral)
        }
    }

    func simulateConnectionToggle() {
        guard canSimulateConnection else { return }

        if isConnected {
            state = .idle
        } else {
            state = .connected(deviceName: "OSO Simulator")
        }
    }

    private func beginDeviceDiscoveryIfPossible() {
        guard isPresentingDeviceScanner,
              let centralManager else {
            return
        }

        switch centralManager.state {
        case .poweredOn:
            state = .searching
            centralManager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
        case .unknown, .resetting:
            break
        case .unsupported, .unauthorized, .poweredOff:
            state = .bluetoothUnavailable
        @unknown default:
            state = .bluetoothUnavailable
        }
    }

    private func prepareCentralManagerAndConnect() {
        guard selectedAccessoryIdentifier != nil else { return }

        if centralManager == nil {
            centralManager = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: true]
            )
            return
        }

        connectToSelectedAccessoryIfPossible()
    }

    private func connectToSelectedAccessoryIfPossible() {
        guard shouldReconnectAutomatically,
              !isPresentingDeviceScanner,
              let centralManager,
              centralManager.state == .poweredOn,
              let selectedAccessoryIdentifier else {
            return
        }

        let knownPeripherals = centralManager.retrievePeripherals(
            withIdentifiers: [selectedAccessoryIdentifier]
        )

        if let peripheral = knownPeripherals.first {
            connect(to: peripheral)
        } else {
            state = .searching
            centralManager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
            )
        }
    }

    private func connect(to peripheral: CBPeripheral) {
        guard shouldReconnectAutomatically else { return }

        centralManager?.stopScan()
        resetHandshakeState()
        targetPeripheral = peripheral
        state = .connecting(deviceName: selectedAccessoryName)
        centralManager?.connect(peripheral)
    }

    private func upsertDiscoveredDevice(
        peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi: NSNumber
    ) {
        discoveredPeripherals[peripheral.identifier] = peripheral

        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = [advertisedName, peripheral.name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? "이름 없는 BLE 기기"
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [])
            .map(\.uuidString)
            .sorted()
        let isConnectable = advertisementData[CBAdvertisementDataIsConnectable] as? Bool ?? true
        let device = OSODiscoveredBluetoothDevice(
            id: peripheral.identifier,
            name: name,
            rssi: rssi.intValue,
            advertisedServiceUUIDs: serviceUUIDs,
            isConnectable: isConnectable
        )

        if let index = discoveredDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredDevices[index] = device
        } else {
            discoveredDevices.append(device)
        }

        discoveredDevices.sort { lhs, rhs in
            if lhs.isPrototype != rhs.isPrototype {
                return lhs.isPrototype
            }
            if lhs.isConnectable != rhs.isConnectable {
                return lhs.isConnectable
            }
            return lhs.rssi > rhs.rssi
        }
    }

    private func markConnected(to peripheral: CBPeripheral) {
        guard peripheral.identifier == targetPeripheral?.identifier else { return }

        reconnectTask?.cancel()
        reconnectTask = nil
        handshakeTask?.cancel()
        handshakeTask = nil
        isIntentionalDisconnect = false
        state = .connected(deviceName: selectedAccessoryName)
    }

    private func startHandshakeTimeout(for peripheral: CBPeripheral) {
        handshakeTask?.cancel()
        handshakeTask = Task { [weak self] in
            do {
                try await Task.sleep(for: OSOBluetoothConfiguration.handshakeTimeout)
            } catch {
                return
            }

            guard let self,
                  self.targetPeripheral?.identifier == peripheral.identifier else {
                return
            }

            if case .connected = self.state { return }
            self.failHandshake(
                "디바이스가 PING에 응답하지 않았습니다.",
                peripheral: peripheral
            )
        }
    }

    private func resetHandshakeState() {
        handshakeTask?.cancel()
        handshakeTask = nil
        commandCharacteristic = nil
        deviceMessageCharacteristic = nil
        hasSentPing = false
    }

    private func failHandshake(_ message: String, peripheral: CBPeripheral) {
        guard targetPeripheral?.identifier == peripheral.identifier else { return }

        resetHandshakeState()
        connectionErrorMessage = message
        isIntentionalDisconnect = true
        state = .idle
        centralManager?.cancelPeripheralConnection(peripheral)
    }

    private func scheduleReconnect(to peripheral: CBPeripheral) {
        guard shouldReconnectAutomatically else {
            state = .idle
            return
        }

        if reconnectTask != nil {
            centralManager?.connect(peripheral)
            return
        }

        state = .reconnecting(deviceName: selectedAccessoryName)
        centralManager?.connect(peripheral)

        reconnectTask = Task { [weak self] in
            do {
                try await Task.sleep(for: OSOBluetoothConfiguration.reconnectGracePeriod)
            } catch {
                return
            }

            guard let self else { return }
            if case .connected = self.state { return }

            self.isIntentionalDisconnect = true
            self.centralManager?.cancelPeripheralConnection(peripheral)
            self.targetPeripheral = nil
            self.state = .idle
        }
    }
}

extension OSODeviceConnectionManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if isPresentingDeviceScanner {
                beginDeviceDiscoveryIfPossible()
            } else {
                connectToSelectedAccessoryIfPossible()
            }
        case .unknown, .resetting:
            state = .idle
        case .unsupported, .unauthorized, .poweredOff:
            reconnectTask?.cancel()
            resetHandshakeState()
            targetPeripheral = nil
            state = .bluetoothUnavailable
        @unknown default:
            state = .bluetoothUnavailable
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        if isPresentingDeviceScanner {
            upsertDiscoveredDevice(
                peripheral: peripheral,
                advertisementData: advertisementData,
                rssi: RSSI
            )
        }

        guard shouldReconnectAutomatically,
              peripheral.identifier == selectedAccessoryIdentifier else {
            return
        }
        connect(to: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        reconnectTask?.cancel()
        reconnectTask = nil
        resetHandshakeState()
        peripheral.delegate = self
        startHandshakeTimeout(for: peripheral)
        peripheral.discoverServices([OSOBluetoothConfiguration.accessoryServiceUUID])
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        guard !isIntentionalDisconnect else {
            isIntentionalDisconnect = false
            targetPeripheral = nil
            state = .idle
            return
        }

        scheduleReconnect(to: peripheral)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        if isIntentionalDisconnect {
            isIntentionalDisconnect = false
            resetHandshakeState()
            targetPeripheral = nil
            state = .idle
        } else {
            resetHandshakeState()
            scheduleReconnect(to: peripheral)
        }
    }
}

extension OSODeviceConnectionManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        if let error {
            failHandshake(
                "디바이스 서비스를 확인하지 못했습니다: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        guard let service = peripheral.services?.first(where: {
            $0.uuid == OSOBluetoothConfiguration.accessoryServiceUUID
        }) else {
            failHandshake("양파카 디바이스의 서비스를 찾지 못했습니다.", peripheral: peripheral)
            return
        }

        peripheral.discoverCharacteristics(
            [
                OSOBluetoothConfiguration.commandCharacteristicUUID,
                OSOBluetoothConfiguration.deviceMessageCharacteristicUUID
            ],
            for: service
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: (any Error)?
    ) {
        guard service.uuid == OSOBluetoothConfiguration.accessoryServiceUUID else { return }

        if let error {
            failHandshake(
                "통신 채널을 확인하지 못했습니다: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        guard let command = service.characteristics?.first(where: {
            $0.uuid == OSOBluetoothConfiguration.commandCharacteristicUUID
        }), let deviceMessage = service.characteristics?.first(where: {
            $0.uuid == OSOBluetoothConfiguration.deviceMessageCharacteristicUUID
        }) else {
            failHandshake("필요한 BLE 통신 채널을 찾지 못했습니다.", peripheral: peripheral)
            return
        }

        guard command.properties.contains(.write) else {
            failHandshake("Command 채널이 WRITE를 지원하지 않습니다.", peripheral: peripheral)
            return
        }

        guard deviceMessage.properties.contains(.notify) else {
            failHandshake("Device Message 채널이 NOTIFY를 지원하지 않습니다.", peripheral: peripheral)
            return
        }

        commandCharacteristic = command
        deviceMessageCharacteristic = deviceMessage
        peripheral.setNotifyValue(true, for: deviceMessage)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.uuid == OSOBluetoothConfiguration.deviceMessageCharacteristicUUID else {
            return
        }

        if let error {
            failHandshake(
                "응답 알림을 활성화하지 못했습니다: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        guard characteristic.isNotifying,
              let commandCharacteristic,
              !hasSentPing else {
            if !characteristic.isNotifying {
                failHandshake("응답 알림이 활성화되지 않았습니다.", peripheral: peripheral)
            }
            return
        }

        hasSentPing = true
        peripheral.writeValue(
            OSOBluetoothConfiguration.pingPayload,
            for: commandCharacteristic,
            type: .withResponse
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.uuid == OSOBluetoothConfiguration.commandCharacteristicUUID,
              let error else {
            return
        }

        failHandshake(
            "PING을 전송하지 못했습니다: \(error.localizedDescription)",
            peripheral: peripheral
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.uuid == OSOBluetoothConfiguration.deviceMessageCharacteristicUUID,
              hasSentPing else {
            return
        }

        if let error {
            failHandshake(
                "디바이스 응답을 받지 못했습니다: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        guard characteristic.value == OSOBluetoothConfiguration.readyPayload else {
            failHandshake("디바이스가 올바른 READY 응답을 보내지 않았습니다.", peripheral: peripheral)
            return
        }

        markConnected(to: peripheral)
    }
}
