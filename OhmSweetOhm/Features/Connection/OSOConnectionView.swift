import SwiftUI

struct OSOConnectionView: View {
    @ObservedObject var manager: OSODeviceConnectionManager

    private var isSearching: Bool {
        if case .scanning = manager.state { return true }
        return false
    }

    var body: some View {
        List {
            Section {
                Label(manager.state.buttonTitle, systemImage: manager.state.isReady
                      ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
                    .foregroundStyle(manager.state.isReady ? .green : .primary)
                    .accessibilityIdentifier("connection-status")

                if manager.canSearchDevices {
                    Button("다시 검색", action: manager.connect)
                        .accessibilityIdentifier("esp32-connection")
                } else {
                    Button(manager.state.isReady ? "연결 해제" : "취소", action: manager.disconnect)
                        .disabled(isDisconnecting)
                        .accessibilityIdentifier("esp32-connection")
                }
                if let message = manager.writeErrorMessage {
                    Text(message).font(.callout).foregroundStyle(.red)
                }
            }

            Section {
                if isSearching {
                    HStack {
                        ProgressView()
                        Text("주변 ESP32를 찾고 있어요")
                    }
                }
                if manager.discoveredDevices.isEmpty {
                    Text("ESP32의 전원을 켜고 가까이에서 검색해 주세요.")
                        .foregroundStyle(.secondary)
                }
                ForEach(manager.discoveredDevices) { device in
                    Button {
                        manager.selectDevice(device.id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "cpu")
                            VStack(alignment: .leading, spacing: 4) {
                                Text(device.name).font(.headline)
                                Text(device.id.uuidString)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if device.rssi != 127 {
                                Text("\(device.rssi) dBm")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .disabled(!(manager.canSearchDevices || isSearching))
                    .accessibilityIdentifier("esp32-device-\(device.id.uuidString)")
                }
            } header: {
                Text("연결할 기기 선택")
            } footer: {
                Text("양파카 연결을 지원하는 기기만 표시됩니다. 이름이 같으면 기기 식별자를 확인해 선택해 주세요. 다른 기기로 바꾸려면 현재 연결을 해제한 뒤 다시 검색해 주세요.")
            }
        }
        .navigationTitle("ESP32 연결")
        .navigationBarTitleDisplayMode(.inline)
        .tint(.orange)
        .task {
            if manager.canSearchDevices { manager.connect() }
        }
        .onDisappear { manager.stopDeviceSearch() }
        .accessibilityIdentifier("attachment-connection-screen")
    }

    private var isDisconnecting: Bool {
        if case .disconnecting = manager.state { return true }
        return false
    }
}
