// DeviceConnectionManager.swift
// BLE 검색 → 기기 선택 → 연결 → 통신 채널 확인 → READY 확인을 관리합니다.
// @MainActor는 화면에서 관찰하는 연결 상태를 메인 실행 영역에서 바꾸도록 합니다.
// 연결을 끊거나 다시 시작하면 이전 비동기 작업을 취소합니다. 예전 기기의 콜백이 새 연결을 바꾸지 않도록 기기와 단계도 검사합니다.
// 전송 데이터·재연결 대상·타임아웃은 실제 ESP32 동작에 영향을 주는 조건입니다.

import Combine
@preconcurrency import CoreBluetooth
import Foundation

@MainActor
final class DeviceConnectionManager: NSObject, ObservableObject {
    enum ConnectionState: Equatable {
        case idle
        case waitingForBluetooth
        case scanning
        case connecting(deviceName: String)
        case discoveringServices(deviceName: String)
        case discoveringCharacteristics(deviceName: String)
        case subscribing(deviceName: String)
        case handshaking(deviceName: String)
        case ready(deviceName: String)
        case disconnecting(deviceName: String)
        case reconnecting(deviceName: String)
        case failed(message: String)

        var buttonTitle: String {
            switch self {
            case .idle, .failed:
                "ESP32 연결"
            case .waitingForBluetooth:
                "Bluetooth 준비 중"
            case .scanning:
                "ESP32 검색 중"
            case let .connecting(deviceName):
                "\(deviceName) 연결 중"
            case let .discoveringServices(deviceName):
                "\(deviceName) 서비스 확인 중"
            case let .discoveringCharacteristics(deviceName):
                "\(deviceName) 채널 확인 중"
            case let .subscribing(deviceName):
                "\(deviceName) Notify 설정 중"
            case let .handshaking(deviceName):
                "\(deviceName) 응답 확인 중"
            case let .ready(deviceName):
                "\(deviceName) 연결됨"
            case let .disconnecting(deviceName):
                "\(deviceName) 연결 해제 중"
            case let .reconnecting(deviceName):
                "\(deviceName) 재연결 중"
            }
        }

        var isReady: Bool {
            if case .ready = self { true } else { false }
        }
    }

    @Published private(set) var state: ConnectionState = .idle
    @Published private(set) var lastRequestedEmotion: Emotion?
    @Published private(set) var lastRequestedExpression: CharacterExpressionRequest?
    @Published private(set) var lastReceivedMessage: Data?
    @Published private(set) var writeErrorMessage: String?
    @Published private(set) var isPhoneAttached: Bool?

    struct DiscoveredDevice: Identifiable {
        let id: UUID
        let name: String
        let rssi: Int
    }
    @Published private(set) var discoveredDevices: [DiscoveredDevice] = []
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]

    var canSearchDevices: Bool {
        switch state {
        case .idle, .failed: true
        default: false
        }
    }

    func selectDevice(_ identifier: UUID) {
        guard targetPeripheral == nil, centralManager?.state == .poweredOn,
              let peripheral = discoveredPeripherals[identifier] else { return }
        switch state {
        case .idle, .failed, .scanning: break
        default: return
        }
        selectedPeripheralIdentifier = identifier
        selectedPeripheralName = discoveredDevices.first { $0.id == identifier }?.name
        shouldReconnectAutomatically = true
        directReconnectAttempts = 0
        hasTriedReconnectScan = false
        writeErrorMessage = nil
        connect(to: peripheral, isReconnect: false)
    }

    func stopDeviceSearch() {
        switch state {
        case .scanning, .waitingForBluetooth: disconnect()
        default: break
        }
    }

    let nfcFeedingResults = PassthroughSubject<(UUID, Bool), Never>()
    @Published private(set) var isNFCFeedingPending = false
    private var pendingNFCFeed: (sequence: UInt32, id: UUID)?
    private var seenNFCTags = Set<UInt32>()
    let nfcTags = PassthroughSubject<(UInt32, UUID), Never>()
    let carrotEvents = PassthroughSubject<CarrotSignal, Never>()
    // A one-shot event for commands actually submitted to the BLE transport.
    // Unlike lastRequestedExpression, this does not replay when a view appears.
    let sentActions = PassthroughSubject<CharacterAction, Never>()
    private var snackEventGate = SnackEventGate()

    @Published private(set) var isLegacyNFCConnection = false
    private var isTerminalSetupFailure = false
    private var messageUUID: CBUUID {
        if isLegacyNFCConnection {
            return BluetoothGATT.legacySnackCharacteristicUUID
        }
        return BluetoothGATT.deviceMessageCharacteristicUUID
    }

    private var expectedServiceUUID: CBUUID {
        if isLegacyNFCConnection {
            return BluetoothGATT.legacySnackServiceUUID
        }
        return BluetoothGATT.serviceUUID
    }

    private var centralManager: CBCentralManager?
    private var targetPeripheral: CBPeripheral?
    private var commandCharacteristic: CBCharacteristic?
    private var deviceMessageCharacteristic: CBCharacteristic?
    private var scanTimeoutTask: Task<Void, Never>?
    private var setupTimeoutTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?

    private enum SetupPhase {
        case connecting
        case discoveringServices
        case discoveringCharacteristics
        case subscribing
        case handshaking
    }

    private struct IntentionalDisconnect {
        let peripheralIdentifier: UUID
        let generation: UInt
    }

    private var selectedPeripheralIdentifier: UUID?
    private var selectedPeripheralName: String?
    private var shouldReconnectAutomatically = false
    private var intentionalDisconnect: IntentionalDisconnect?
    private var isReconnectScan = false
    private var hasTriedReconnectScan = false
    private var directReconnectAttempts = 0
    private var connectionGeneration: UInt = 0
    private var isConnectionRequestInFlight = false
    private var isAwaitingFailureDisconnect = false

    private enum CommandWritePurpose {
        case ping
        case phoneAttachmentStateRequest
        case expression
    }

    private struct PendingCommandWrite {
        let generation: UInt
        let purpose: CommandWritePurpose
    }

    private var pendingCommandWrites: [PendingCommandWrite] = []

    override init() {
        if let identifier = UserDefaults.standard.string(
            forKey: BluetoothGATT.StorageKey.peripheralIdentifier
        ) {
            selectedPeripheralIdentifier = UUID(uuidString: identifier)
        }
        selectedPeripheralName = UserDefaults.standard.string(
            forKey: BluetoothGATT.StorageKey.peripheralName
        )
        super.init()
    }

    func toggleConnection() {
        switch state {
        case .idle, .failed:
            connect()
        case .waitingForBluetooth,
             .scanning,
             .connecting,
             .discoveringServices,
             .discoveringCharacteristics,
             .subscribing,
             .handshaking,
             .ready,
             .reconnecting:
            disconnect()
        case .disconnecting:
            break
        }
    }

    func connect() {
        guard canSearchDevices else { return }

        discoveredDevices = []
        discoveredPeripherals = [:]
        cancelTasks()
        centralManager?.stopScan()
        advanceConnectionGeneration()
        resetTransportState()
        shouldReconnectAutomatically = true
        intentionalDisconnect = nil
        isConnectionRequestInFlight = false
        isAwaitingFailureDisconnect = false
        isReconnectScan = false
        directReconnectAttempts = 0
        hasTriedReconnectScan = false
        writeErrorMessage = nil
        lastReceivedMessage = nil
        isTerminalSetupFailure = false

        guard let centralManager else {
            state = .waitingForBluetooth
            self.centralManager = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: true]
            )
            return
        }

        startConnectionIfPossible(using: centralManager)
    }

    func forgetDevice() {
        disconnect()
        selectedPeripheralIdentifier = nil
        selectedPeripheralName = nil
        UserDefaults.standard.removeObject(forKey: BluetoothGATT.StorageKey.peripheralIdentifier)
        UserDefaults.standard.removeObject(forKey: BluetoothGATT.StorageKey.peripheralName)
    }

    func disconnect() {
        guard !isDisconnecting else { return }

        let peripheralToDisconnect = targetPeripheral
        shouldReconnectAutomatically = false
        isReconnectScan = false
        cancelTasks()
        centralManager?.stopScan()
        let disconnectGeneration = advanceConnectionGeneration()
        resetCharacteristics()
        lastRequestedEmotion = nil
        lastRequestedExpression = nil
        lastReceivedMessage = nil
        writeErrorMessage = nil

        guard let peripheralToDisconnect else {
            intentionalDisconnect = nil
            resetTransportState()
            isConnectionRequestInFlight = false
            isAwaitingFailureDisconnect = false
            state = .idle
            return
        }

        intentionalDisconnect = IntentionalDisconnect(
            peripheralIdentifier: peripheralToDisconnect.identifier,
            generation: disconnectGeneration
        )
        isConnectionRequestInFlight = false
        isAwaitingFailureDisconnect = false
        state = .disconnecting(deviceName: displayName(for: peripheralToDisconnect))

        guard peripheralToDisconnect.state != .disconnected else {
            finishIntentionalDisconnect(for: peripheralToDisconnect)
            return
        }
        centralManager?.cancelPeripheralConnection(peripheralToDisconnect)
    }

    /// The acknowledgement means the firmware accepted the motion, not physical completion.
    func sendNFCFeeding(sequence: UInt32, requestID: UUID, emotion: Emotion) -> Bool {
        guard state.isReady, !isLegacyNFCConnection, pendingNFCFeed == nil,
              let targetPeripheral, let commandCharacteristic,
              let payload = NFCFeedingProtocol.feed(sequence: sequence, emotion: emotion) else { return false }
        pendingNFCFeed = (sequence, requestID)
        isNFCFeedingPending = true
        pendingCommandWrites.append(PendingCommandWrite(generation: connectionGeneration, purpose: .expression))
        targetPeripheral.writeValue(payload, for: commandCharacteristic, type: .withResponse)
        return true
    }

    @discardableResult
    func sendEmotion(_ emotion: Emotion) -> Bool {
        send(.emotion(emotion))
    }

    @discardableResult
    func sendAction(_ action: CharacterAction) -> Bool {
        send(.action(action))
    }

    /// READY transport를 통해 감정과 행동을 서로 다른 v1 메시지 타입으로 전송합니다.
    @discardableResult
    func send(_ request: CharacterExpressionRequest) -> Bool {
        if state.isReady && isLegacyNFCConnection {
            // The old NFC-only firmware has no command characteristic.
#if DEBUG
            print("[ExpressionBLE] skipped request=\(request) reason=legacy_nfc")
#endif
            recordRequestedExpression(request)
            return true
        }
        guard state.isReady,
              let targetPeripheral,
              let commandCharacteristic else {
#if DEBUG
            print("[ExpressionBLE] skipped request=\(request) reason=transport_not_ready")
#endif
            reportError("ESP32가 READY 상태가 아닙니다.")
            return false
        }

        writeErrorMessage = nil
        guard let payload = BinaryProtocolV1.encodeExpression(request) else {
            // Eye-only expressions must never send unknown v1 emotion bytes.
#if DEBUG
            print("[ExpressionBLE] skipped request=\(request) reason=unsupported_firmware_expression")
#endif
            recordRequestedExpression(request)
            return true
        }
#if DEBUG
        let packet = payload.map { String(format: "%02X", $0) }.joined(separator: " ")
        print("[ExpressionBLE] write request=\(request) packet=\(packet) generation=\(connectionGeneration)")
#endif
        pendingCommandWrites.append(
            PendingCommandWrite(
                generation: connectionGeneration,
                purpose: .expression
            )
        )
        targetPeripheral.writeValue(
            payload,
            for: commandCharacteristic,
            type: .withResponse
        )
        recordRequestedExpression(request)
        if case let .action(action) = request {
            sentActions.send(action)
        }
        return true
    }

    private func recordRequestedExpression(_ request: CharacterExpressionRequest) {
        lastRequestedExpression = request
        if case let .emotion(emotion) = request {
            lastRequestedEmotion = emotion
        } else {
            lastRequestedEmotion = nil
        }
    }

    private func startConnectionIfPossible(using central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            // Search for the preferred test device; remembered-device recovery stays ID-bound.
            guard targetPeripheral == nil else { return }
            startScanning(isReconnect: isReconnectScan)
        case .unknown, .resetting:
            state = .waitingForBluetooth
        case .poweredOff:
            handleUnavailableBluetooth("Bluetooth가 꺼져 있어요")
        case .unauthorized:
            handleUnavailableBluetooth("Bluetooth 권한이 필요해요")
        case .unsupported:
            handleUnavailableBluetooth("Bluetooth를 지원하지 않아요")
        @unknown default:
            handleUnavailableBluetooth("Bluetooth 상태를 확인할 수 없어요")
        }
    }

    private func startScanning(isReconnect: Bool) {
        guard shouldReconnectAutomatically,
              let centralManager,
              centralManager.state == .poweredOn else {
            return
        }

        scanTimeoutTask?.cancel()
        centralManager.stopScan()
        resetTransportState()
        let generation = advanceConnectionGeneration()
        isReconnectScan = isReconnect
        state = isReconnect
            ? .reconnecting(deviceName: currentDeviceName)
            : .scanning
        centralManager.scanForPeripherals(
            // Some ESP32 firmware omits the service UUID from its advertisement.
            // Find the preferred device by name even when the service is not advertised.
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )

        scanTimeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(for: BluetoothGATT.scanTimeout)
            } catch {
                return
            }

            guard let self,
                  self.connectionGeneration == generation,
                  self.shouldReconnectAutomatically,
                  self.targetPeripheral == nil,
                  self.isScanningPhase(isReconnect: isReconnect),
                  self.centralManager?.state == .poweredOn else {
                return
            }
            self.centralManager?.stopScan()
            self.isReconnectScan = false
            self.shouldReconnectAutomatically = false
            if !isReconnect && !self.discoveredDevices.isEmpty {
                self.state = .idle
            } else {
                let message = isReconnect ? (self.writeErrorMessage ?? "선택한 기기를 다시 찾지 못했어요") : "주변 BLE 기기를 찾지 못했어요. 기기의 전원과 광고 상태를 확인하고 다시 검색해 주세요."
                self.reportError(message)
                self.state = .failed(message: message)
            }
        }
    }

    private func connect(to peripheral: CBPeripheral, isReconnect: Bool) {
        guard shouldReconnectAutomatically,
              centralManager?.state == .poweredOn else {
            return
        }

        cancelTasks()
        centralManager?.stopScan()
        advanceConnectionGeneration()
        isReconnectScan = false
        isTerminalSetupFailure = false
        resetTransportState()
        targetPeripheral = peripheral
        isConnectionRequestInFlight = true
        isAwaitingFailureDisconnect = false
        state = isReconnect
            ? .reconnecting(deviceName: displayName(for: peripheral))
            : .connecting(deviceName: displayName(for: peripheral))
        startSetupTimeout(
            message: "ESP32 연결 시간이 초과됐어요",
            peripheral: peripheral,
            expectedPhase: .connecting
        )
        centralManager?.connect(peripheral)
    }

    private func startSetupTimeout(
        message: String,
        peripheral: CBPeripheral,
        expectedPhase: SetupPhase
    ) {
        setupTimeoutTask?.cancel()
        let generation = connectionGeneration
        setupTimeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(for: BluetoothGATT.setupTimeout)
            } catch {
                return
            }

            guard let self,
                  self.connectionGeneration == generation,
                  self.isInSetupPhase(expectedPhase),
                  self.targetPeripheral?.identifier == peripheral.identifier else {
                return
            }
            self.handleConnectionFailure(message, peripheral: peripheral)
        }
    }

    private func handleConnectionFailure(_ message: String, peripheral: CBPeripheral, retry: Bool = true) {
        guard targetPeripheral?.identifier == peripheral.identifier else { return }

        reportError(message)
        isTerminalSetupFailure = !retry
        if !retry { shouldReconnectAutomatically = false }
        setupTimeoutTask?.cancel()
        setupTimeoutTask = nil
        resetCharacteristics()
        isConnectionRequestInFlight = false

        if shouldReconnectAutomatically {
            state = .reconnecting(deviceName: displayName(for: peripheral))
            isAwaitingFailureDisconnect = true
            centralManager?.cancelPeripheralConnection(peripheral)
        } else {
            isAwaitingFailureDisconnect = true
            state = .failed(message: message)
            centralManager?.cancelPeripheralConnection(peripheral)
        }
    }

    private func scheduleReconnect(to peripheral: CBPeripheral) {
        guard shouldReconnectAutomatically else {
            state = .idle
            return
        }

        reconnectTask?.cancel()
        reconnectTask = nil
        resetCharacteristics()
        isConnectionRequestInFlight = false
        isAwaitingFailureDisconnect = false
        let generation = advanceConnectionGeneration()

        if directReconnectAttempts < BluetoothGATT.maximumDirectReconnectAttempts {
            directReconnectAttempts += 1
            state = .reconnecting(deviceName: displayName(for: peripheral))
            reconnectTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: BluetoothGATT.reconnectDelay)
                } catch {
                    return
                }

                guard let self,
                      self.connectionGeneration == generation,
                      self.shouldReconnectAutomatically,
                      self.targetPeripheral?.identifier == peripheral.identifier,
                      self.isWaitingForDirectReconnect else {
                    return
                }
                self.connect(to: peripheral, isReconnect: true)
            }
            return
        }

        guard !hasTriedReconnectScan else {
            shouldReconnectAutomatically = false
            let message = writeErrorMessage ?? "ESP32에 다시 연결하지 못했어요"
            reportError(message)
            state = .failed(message: message)
            targetPeripheral = nil
            return
        }

        hasTriedReconnectScan = true
        targetPeripheral = nil
        startScanning(isReconnect: true)
    }

    private func markReady(peripheral: CBPeripheral) {
        guard targetPeripheral?.identifier == peripheral.identifier,
              (isInSetupPhase(.handshaking) || (isLegacyNFCConnection && isInSetupPhase(.subscribing))) else {
            return
        }

        setupTimeoutTask?.cancel()
        setupTimeoutTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        directReconnectAttempts = 0
        hasTriedReconnectScan = false
        writeErrorMessage = nil

        selectedPeripheralIdentifier = peripheral.identifier
        selectedPeripheralName = displayName(for: peripheral)
        UserDefaults.standard.set(
            peripheral.identifier.uuidString,
            forKey: BluetoothGATT.StorageKey.peripheralIdentifier
        )
        UserDefaults.standard.set(
            selectedPeripheralName,
            forKey: BluetoothGATT.StorageKey.peripheralName
        )
        state = .ready(deviceName: currentDeviceName)
        if !isLegacyNFCConnection {
            requestCurrentPhoneAttachmentState(from: peripheral)
        }
    }

    private func requestCurrentPhoneAttachmentState(from peripheral: CBPeripheral) {
        guard state.isReady,
              isCurrentTarget(peripheral),
              let commandCharacteristic else {
            return
        }

        isPhoneAttached = nil
        pendingCommandWrites.append(
            PendingCommandWrite(
                generation: connectionGeneration,
                purpose: .phoneAttachmentStateRequest
            )
        )
        peripheral.writeValue(
            BinaryProtocolV1.requestPhoneAttachmentState,
            for: commandCharacteristic,
            type: .withResponse
        )
    }

    private func cancelTasks() {
        scanTimeoutTask?.cancel()
        scanTimeoutTask = nil
        setupTimeoutTask?.cancel()
        setupTimeoutTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
    }

    private func resetTransportState() {
        resetCharacteristics()
        targetPeripheral = nil
    }

    private func resetCharacteristics() {
        isLegacyNFCConnection = false
        snackEventGate.reset()
        seenNFCTags.removeAll()
        pendingNFCFeed = nil
        isNFCFeedingPending = false
        commandCharacteristic = nil
        deviceMessageCharacteristic = nil
        pendingCommandWrites.removeAll(keepingCapacity: true)
        isPhoneAttached = nil
    }

    @discardableResult
    private func advanceConnectionGeneration() -> UInt {
        connectionGeneration &+= 1
        return connectionGeneration
    }

    private func handleUnavailableBluetooth(_ message: String) {
        let peripheralToDisconnect = targetPeripheral
        shouldReconnectAutomatically = false
        intentionalDisconnect = nil
        isReconnectScan = false
        isConnectionRequestInFlight = false
        isAwaitingFailureDisconnect = false
        cancelTasks()
        centralManager?.stopScan()
        advanceConnectionGeneration()
        resetTransportState()
        reportError(message)
        state = .failed(message: message)

        if let peripheralToDisconnect {
            peripheralToDisconnect.delegate = nil
            centralManager?.cancelPeripheralConnection(peripheralToDisconnect)
        }
    }

    private func finishIntentionalDisconnect(for peripheral: CBPeripheral) {
        guard let intentionalDisconnect,
              intentionalDisconnect.peripheralIdentifier == peripheral.identifier,
              intentionalDisconnect.generation == connectionGeneration,
              targetPeripheral?.identifier == peripheral.identifier,
              isDisconnecting else {
            return
        }

        self.intentionalDisconnect = nil
        peripheral.delegate = nil
        isConnectionRequestInFlight = false
        isAwaitingFailureDisconnect = false
        resetTransportState()
        advanceConnectionGeneration()
        state = .idle
    }

    private func reportError(_ message: String) {
        writeErrorMessage = message
#if DEBUG
        print("[OSOBluetooth] \(message)")
#endif
    }

    private func isCurrentTarget(_ peripheral: CBPeripheral) -> Bool {
        targetPeripheral?.identifier == peripheral.identifier
    }

    private var isDisconnecting: Bool {
        if case .disconnecting = state { true } else { false }
    }

    private var isWaitingForDirectReconnect: Bool {
        guard !isReconnectScan, !isConnectionRequestInFlight else { return false }
        if case .reconnecting = state { return true }
        return false
    }

    private func isScanningPhase(isReconnect: Bool) -> Bool {
        if isReconnect {
            guard isReconnectScan else { return false }
            if case .reconnecting = state { return true }
            return false
        }

        guard !isReconnectScan else { return false }
        if case .scanning = state { return true }
        return false
    }

    private func isInSetupPhase(_ phase: SetupPhase) -> Bool {
        switch (phase, state) {
        case (.connecting, .connecting),
             (.connecting, .reconnecting),
             (.discoveringServices, .discoveringServices),
             (.discoveringCharacteristics, .discoveringCharacteristics),
             (.subscribing, .subscribing),
             (.handshaking, .handshaking):
            true
        default:
            false
        }
    }

    private static func sortableSignalStrength(_ rssi: Int) -> Int {
        if rssi == 127 {
            return Int.min
        }
        return rssi
    }

    private func displayName(for peripheral: CBPeripheral) -> String {
        for device in discoveredDevices {
            if device.id == peripheral.identifier {
                return device.name
            }
        }
        if let peripheralName = peripheral.name {
            return peripheralName
        }
        if peripheral.identifier == selectedPeripheralIdentifier {
            if let selectedPeripheralName {
                return selectedPeripheralName
            }
        }
        return "ESP32"
    }

    private var currentDeviceName: String {
        if let targetPeripheral {
            displayName(for: targetPeripheral)
        } else {
            selectedPeripheralName ?? "ESP32"
        }
    }
}

extension DeviceConnectionManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard shouldReconnectAutomatically else {
            if central.state == .poweredOn, case .waitingForBluetooth = state {
                state = .idle
            }
            return
        }
        startConnectionIfPossible(using: central)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard targetPeripheral == nil,
              isScanningPhase(isReconnect: isReconnectScan) else {
            return
        }

        if isReconnectScan {
            // Never fall back to a different nearby device after losing the selected one.
            guard peripheral.identifier == selectedPeripheralIdentifier else { return }
            connect(to: peripheral, isReconnect: true)
        } else {
            discoveredPeripherals[peripheral.identifier] = peripheral
            let names = [advertisementData[CBAdvertisementDataLocalNameKey] as? String, peripheral.name]
            var name = "이름 없는 BLE 기기"
            // 광고 이름 → 기기 이름 순서로 처음 발견한 빈 문자열이 아닌 이름을 사용합니다.
            for candidate in names {
                if let candidate {
                    let trimmedName = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedName.isEmpty {
                        name = trimmedName
                        break
                    }
                }
            }
            let device = DiscoveredDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
            discoveredDevices.removeAll { $0.id == device.id }
            discoveredDevices.append(device)
            discoveredDevices.sort { first, second in
                // RSSI 127은 신호 세기를 알 수 없다는 값이므로 목록 뒤로 보냅니다.
                let firstSignal = Self.sortableSignalStrength(first.rssi)
                let secondSignal = Self.sortableSignalStrength(second.rssi)
                if firstSignal == secondSignal {
                    return first.id.uuidString < second.id.uuidString
                }
                return firstSignal > secondSignal
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrentTarget(peripheral),
              isConnectionRequestInFlight,
              isInSetupPhase(.connecting) else {
            return
        }

        setupTimeoutTask?.cancel()
        isConnectionRequestInFlight = false
        peripheral.delegate = self
        state = .discoveringServices(deviceName: displayName(for: peripheral))
        startSetupTimeout(
            message: "ESP32 서비스를 확인하지 못했어요",
            peripheral: peripheral,
            expectedPhase: .discoveringServices
        )
        peripheral.discoverServices([BluetoothGATT.serviceUUID, BluetoothGATT.legacySnackServiceUUID])
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral) else { return }

        setupTimeoutTask?.cancel()
        setupTimeoutTask = nil

        if isDisconnecting {
            finishIntentionalDisconnect(for: peripheral)
            return
        }

        guard isConnectionRequestInFlight || isAwaitingFailureDisconnect,
              isInSetupPhase(.connecting) || isWaitingForDirectReconnect else {
            return
        }

        isConnectionRequestInFlight = false

        reportError(
            error.map { "ESP32 연결 실패: \($0.localizedDescription)" }
                ?? "ESP32 연결에 실패했어요"
        )
        peripheral.delegate = nil
        scheduleReconnect(to: peripheral)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        timestamp: CFAbsoluteTime,
        isReconnecting: Bool,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral) else { return }

        setupTimeoutTask?.cancel()
        setupTimeoutTask = nil

        if isDisconnecting {
            finishIntentionalDisconnect(for: peripheral)
            return
        }

        let acceptsUnexpectedDisconnect: Bool = switch state {
        case .connecting,
             .discoveringServices,
             .discoveringCharacteristics,
             .subscribing,
             .handshaking,
             .ready:
            true
        case .idle,
             .waitingForBluetooth,
             .scanning,
             .disconnecting,
             .reconnecting,
             .failed:
            false
        }

        guard acceptsUnexpectedDisconnect || isAwaitingFailureDisconnect else { return }

        // A cleanup disconnect must not overwrite the original setup failure.
        if !isAwaitingFailureDisconnect {
            reportError(
                error.map { "ESP32 연결 끊김: \($0.localizedDescription)" }
                    ?? "ESP32 연결이 예기치 않게 끊어졌어요"
            )
        }
        peripheral.delegate = nil
        if isTerminalSetupFailure {
            isAwaitingFailureDisconnect = false
            resetTransportState()
            return // Keep the precise failed state for the picker.
        }
        scheduleReconnect(to: peripheral)
    }
}

extension DeviceConnectionManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isCurrentTarget(peripheral),
              isInSetupPhase(.discoveringServices) else {
            return
        }

        setupTimeoutTask?.cancel()

        if let error {
            handleConnectionFailure(
                "ESP32 서비스 확인 실패: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        guard let service = BluetoothGATT.preferredService(in: peripheral.services ?? []) else {
            handleConnectionFailure("선택한 기기는 양파카 통신 서비스를 지원하지 않아요. ESP32 펌웨어를 확인해 주세요.", peripheral: peripheral, retry: false)
            return
        }
        isLegacyNFCConnection = service.uuid == BluetoothGATT.legacySnackServiceUUID

        state = .discoveringCharacteristics(deviceName: displayName(for: peripheral))
        startSetupTimeout(
            message: "ESP32 통신 채널을 확인하지 못했어요",
            peripheral: peripheral,
            expectedPhase: .discoveringCharacteristics
        )
        let characteristicUUIDs: [CBUUID]
        if isLegacyNFCConnection {
            characteristicUUIDs = [BluetoothGATT.legacySnackCharacteristicUUID]
        } else {
            characteristicUUIDs = [
                BluetoothGATT.commandCharacteristicUUID,
                BluetoothGATT.deviceMessageCharacteristicUUID
            ]
        }
        peripheral.discoverCharacteristics(characteristicUUIDs, for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral),
              isInSetupPhase(.discoveringCharacteristics),
              service.uuid == expectedServiceUUID else {
            return
        }
        setupTimeoutTask?.cancel()

        if let error {
            handleConnectionFailure(
                "ESP32 통신 채널 확인 실패: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        if isLegacyNFCConnection {
            guard let message = service.characteristics?.first(where: {
                $0.uuid == BluetoothGATT.legacySnackCharacteristicUUID && $0.properties.contains(.notify)
            }) else {
                handleConnectionFailure("예전 NFC 알림 채널을 찾지 못했어요", peripheral: peripheral, retry: false)
                return
            }
            deviceMessageCharacteristic = message
            state = .subscribing(deviceName: displayName(for: peripheral))
            startSetupTimeout(message: "NFC 알림 구독 시간이 초과됐어요", peripheral: peripheral, expectedPhase: .subscribing)
            peripheral.setNotifyValue(true, for: message)
            return
        }

        guard let command = service.characteristics?.first(where: {
            $0.uuid == BluetoothGATT.commandCharacteristicUUID
        }), command.properties.contains(.write) else {
            handleConnectionFailure("이 펌웨어에는 양파카 감정 명령 채널이 없어요", peripheral: peripheral, retry: false)
            return
        }

        guard let deviceMessage = service.characteristics?.first(where: {
            $0.uuid == BluetoothGATT.deviceMessageCharacteristicUUID
        }), deviceMessage.properties.contains(.notify) else {
            handleConnectionFailure("이 펌웨어에는 양파카 알림 채널이 없어요", peripheral: peripheral, retry: false)
            return
        }

        commandCharacteristic = command
        deviceMessageCharacteristic = deviceMessage
        state = .subscribing(deviceName: displayName(for: peripheral))
        startSetupTimeout(
            message: "ESP32 Notify 설정 시간이 초과됐어요",
            peripheral: peripheral,
            expectedPhase: .subscribing
        )
        peripheral.setNotifyValue(true, for: deviceMessage)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral),
              isInSetupPhase(.subscribing),
              characteristic === deviceMessageCharacteristic,
              characteristic.uuid == messageUUID else {
            return
        }
        setupTimeoutTask?.cancel()

        if let error {
            handleConnectionFailure(
                "ESP32 Notify 설정 실패: \(error.localizedDescription)",
                peripheral: peripheral
            )
            return
        }

        if isLegacyNFCConnection && characteristic.isNotifying {
            markReady(peripheral: peripheral)
            return
        }
        guard characteristic.isNotifying, let commandCharacteristic else {
            handleConnectionFailure("ESP32 Notify를 활성화하지 못했어요", peripheral: peripheral)
            return
        }

        state = .handshaking(deviceName: displayName(for: peripheral))
        startSetupTimeout(
            message: "ESP32 READY 응답 시간이 초과됐어요",
            peripheral: peripheral,
            expectedPhase: .handshaking
        )
        pendingCommandWrites.append(
            PendingCommandWrite(
                generation: connectionGeneration,
                purpose: .ping
            )
        )
        peripheral.writeValue(
            BluetoothGATT.ping,
            for: commandCharacteristic,
            type: .withResponse
        )
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral),
              characteristic === commandCharacteristic,
              characteristic.uuid == BluetoothGATT.commandCharacteristicUUID else {
            return
        }

        guard !pendingCommandWrites.isEmpty else { return }
        let pendingWrite = pendingCommandWrites.removeFirst()
#if DEBUG
        if case .expression = pendingWrite.purpose {
            print("[ExpressionBLE] write_response generation=\(pendingWrite.generation) current=\(connectionGeneration) error=\(error?.localizedDescription ?? "none")")
        }
#endif
        guard pendingWrite.generation == connectionGeneration,
              let error else {
            return
        }

        switch pendingWrite.purpose {
        case .ping:
            handleConnectionFailure(
                "ESP32 PING 전송 실패: \(error.localizedDescription)",
                peripheral: peripheral
            )
        case .phoneAttachmentStateRequest:
            isPhoneAttached = nil
            reportError("아이폰 부착 상태 요청 실패: \(error.localizedDescription)")
        case .expression:
            reportError("감정·행동 전송 실패: \(error.localizedDescription)")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard isCurrentTarget(peripheral),
              characteristic === deviceMessageCharacteristic,
              characteristic.uuid == messageUUID else {
            return
        }

        if let error {
            if case .handshaking = state {
                handleConnectionFailure(
                    "ESP32 응답 수신 실패: \(error.localizedDescription)",
                    peripheral: peripheral
                )
            } else if state.isReady {
                reportError("ESP32 메시지 수신 실패: \(error.localizedDescription)")
            }
            return
        }

        guard let value = characteristic.value else { return }

        if case .handshaking = state {
            guard value == BluetoothGATT.ready else {
                handleConnectionFailure("ESP32가 올바른 READY를 보내지 않았어요", peripheral: peripheral)
                return
            }
            markReady(peripheral: peripheral)
        } else if state.isReady {
            lastReceivedMessage = value
            if let message = NFCFeedingProtocol.decode(value) {
                switch message {
                case let .tag(sequence, _):
                    // Bounded connection lifetime; refuse further tags rather than forget duplicates.
                    guard seenNFCTags.count < 4096, seenNFCTags.insert(sequence).inserted else { return }
                    nfcTags.send((sequence, UUID()))
                case let .acknowledgement(sequence, accepted):
                    guard let pending = pendingNFCFeed, pending.sequence == sequence else { return }
                    pendingNFCFeed = nil
                    isNFCFeedingPending = false
                    nfcFeedingResults.send((pending.id, accepted))
                }
                return
            }
            if let message = BinaryProtocolV1.decodeDeviceMessage(value) {
                switch message {
                case let .phoneAttachment(isAttached):
                    isPhoneAttached = isAttached
                }
                return
            }
            if let signal = snackEventGate.accept(value, at: ProcessInfo.processInfo.systemUptime) {
                carrotEvents.send(signal)
            }
        }
    }
}
