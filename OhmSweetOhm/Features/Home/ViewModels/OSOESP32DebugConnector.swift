@preconcurrency import CoreBluetooth
import Combine

#if DEBUG
final class OSOESP32DebugConnector: NSObject, ObservableObject {
    enum State: Equatable {
        case idle
        case waitingForBluetooth
        case scanning
        case connecting(String)
        case connected(String)
        case failed(String)

        var buttonTitle: String {
            switch self {
            case .idle, .failed: "ESP32 연결"
            case .waitingForBluetooth: "Bluetooth 준비 중"
            case .scanning: "ESP32 검색 중"
            case .connecting(let name): "\(name) 연결 중"
            case .connected(let name): "\(name) 연결됨"
            }
        }

        var isConnected: Bool {
            if case .connected = self { true } else { false }
        }
    }

    @Published private(set) var state = State.idle

    private var centralManager: CBCentralManager?
    private var connectedPeripheral: CBPeripheral?
    private var scanTimeoutTask: Task<Void, Never>?
    private var shouldStartWhenPoweredOn = false

    func toggleConnection() {
        if let connectedPeripheral {
            centralManager?.cancelPeripheralConnection(connectedPeripheral)
            return
        }

        guard let centralManager else {
            shouldStartWhenPoweredOn = true
            state = .waitingForBluetooth
            self.centralManager = CBCentralManager(delegate: self, queue: nil)
            return
        }
        guard centralManager.state == .poweredOn else {
            shouldStartWhenPoweredOn = true
            state = .waitingForBluetooth
            return
        }
        startScanning()
    }

    private func startScanning() {
        guard let centralManager else { return }
        scanTimeoutTask?.cancel()
        centralManager.stopScan()
        state = .scanning
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )

        scanTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self else { return }
            centralManager.stopScan()
            state = .failed("ESP32를 찾지 못했어요")
        }
    }

    private func displayName(
        for peripheral: CBPeripheral,
        advertisementData: [String: Any]? = nil
    ) -> String {
        let advertisedName = advertisementData?[CBAdvertisementDataLocalNameKey]
            as? String
        return advertisedName ?? peripheral.name ?? "ESP32"
    }
}

extension OSOESP32DebugConnector: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if shouldStartWhenPoweredOn {
                shouldStartWhenPoweredOn = false
                startScanning()
            } else if connectedPeripheral == nil {
                state = .idle
            }
        case .poweredOff:
            state = .failed("Bluetooth가 꺼져 있어요")
        case .unauthorized:
            state = .failed("Bluetooth 권한이 필요해요")
        case .unsupported:
            state = .failed("Bluetooth를 지원하지 않아요")
        case .resetting, .unknown:
            state = .waitingForBluetooth
        @unknown default:
            state = .failed("Bluetooth 상태를 확인할 수 없어요")
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = displayName(
            for: peripheral,
            advertisementData: advertisementData
        )
        guard name.localizedCaseInsensitiveContains("ESP32") else { return }

        scanTimeoutTask?.cancel()
        central.stopScan()
        connectedPeripheral = peripheral
        state = .connecting(name)
        central.connect(peripheral)
    }

    func centralManager(
        _ central: CBCentralManager,
        didConnect peripheral: CBPeripheral
    ) {
        scanTimeoutTask?.cancel()
        state = .connected(displayName(for: peripheral))
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connectedPeripheral = nil
        state = .failed(error?.localizedDescription ?? "ESP32 연결에 실패했어요")
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        timestamp: CFAbsoluteTime,
        isReconnecting: Bool,
        error: Error?
    ) {
        connectedPeripheral = nil
        state = error == nil
            ? .idle
            : .failed(error?.localizedDescription ?? "ESP32 연결이 끊겼어요")
    }
}
#endif
