import SwiftUI

struct OSODeviceConnectionStatusView: View {
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                if deviceConnectionManager.showsActivity {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.primary)
                } else {
                    Image(systemName: connectionIconName)
                }

                Text(deviceConnectionManager.statusText)
                    .font(.caption.weight(.semibold))
            }

            if !deviceConnectionManager.isConnected {
                HStack(spacing: 8) {
                    if deviceConnectionManager.hasConfiguredAccessory {
                        Button("다시 연결") {
                            deviceConnectionManager.connectConfiguredAccessory()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("다른 기기 찾기") {
                            deviceConnectionManager.presentDeviceScanner()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button("기기 연결") {
                            deviceConnectionManager.presentDeviceScanner()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

#if DEBUG
                    if deviceConnectionManager.canSimulateConnection {
                        Button("연결 테스트") {
                            deviceConnectionManager.simulateConnectionToggle()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
#endif
                }
                .font(.caption.bold())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
        .sheet(
            isPresented: Binding(
                get: { deviceConnectionManager.isPresentingDeviceScanner },
                set: { isPresented in
                    if !isPresented {
                        deviceConnectionManager.dismissDeviceScanner()
                    }
                }
            )
        ) {
            OSOBluetoothDevicePickerView()
                .environmentObject(deviceConnectionManager)
        }
        .alert(
            "연결할 수 없습니다",
            isPresented: Binding(
                get: { deviceConnectionManager.connectionErrorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        deviceConnectionManager.connectionErrorMessage = nil
                    }
                }
            )
        ) {
            Button("확인", role: .cancel) {
                deviceConnectionManager.connectionErrorMessage = nil
            }
        } message: {
            Text(deviceConnectionManager.connectionErrorMessage ?? "다시 시도해 주세요.")
        }
    }

    private var connectionIconName: String {
        switch deviceConnectionManager.state {
        case .bluetoothUnavailable:
            "antenna.radiowaves.left.and.right.slash"
        case .connected:
            "antenna.radiowaves.left.and.right"
        case .idle, .searching, .connecting, .reconnecting:
            "externaldrive.badge.wifi"
        }
    }
}

private struct OSOBluetoothDevicePickerView: View {
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager

    var body: some View {
        NavigationStack {
            Group {
                if case .bluetoothUnavailable = deviceConnectionManager.state {
                    ContentUnavailableView {
                        Label("Bluetooth를 사용할 수 없음", systemImage: "antenna.radiowaves.left.and.right.slash")
                    } description: {
                        Text("iPhone의 Bluetooth와 앱의 Bluetooth 권한을 확인해 주세요.")
                    }
                } else if deviceConnectionManager.discoveredDevices.isEmpty {
                    ContentUnavailableView {
                        Label("BLE 기기를 찾는 중", systemImage: "antenna.radiowaves.left.and.right")
                    } description: {
                        Text("기기의 전원과 Bluetooth 광고 상태를 확인해 주세요.")
                    } actions: {
                        ProgressView()
                    }
                } else {
                    List(deviceConnectionManager.discoveredDevices) { device in
                        Button {
                            deviceConnectionManager.selectDevice(device)
                        } label: {
                            deviceRow(device)
                        }
                        .buttonStyle(.plain)
                        .disabled(!device.isConnectable)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("주변 BLE 기기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        deviceConnectionManager.dismissDeviceScanner()
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        deviceConnectionManager.restartDeviceDiscovery()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("다시 검색")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("모든 BLE 광고를 표시합니다. TILT-BLE-TEST를 선택하면 PING → READY 확인 후 연결됩니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func deviceRow(_ device: OSODiscoveredBluetoothDevice) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(device.name)
                    .font(.headline)
                    .foregroundStyle(device.isConnectable ? .primary : .secondary)

                if device.isPrototype {
                    Text("추천")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.blue, in: Capsule())
                }

                Spacer()

                Text("\(device.rssi) dBm")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Text(serviceDescription(for: device))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if !device.isConnectable {
                Text("연결할 수 없는 광고")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 3)
    }

    private func serviceDescription(for device: OSODiscoveredBluetoothDevice) -> String {
        guard !device.advertisedServiceUUIDs.isEmpty else {
            return "광고 Service UUID 없음"
        }
        return device.advertisedServiceUUIDs.joined(separator: ", ")
    }
}
