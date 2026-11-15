// ConnectionView.swift
// 낮 버전은 시연용 연결 화면을, 그 외 버전은 실제 BLE 연결 상태를 표시합니다.
// 실제 연결·해제·재검색은 DeviceConnectionManager에 요청하고 화면은 그 상태를 관찰합니다.

import SwiftUI

struct ConnectionView: View {
    @ObservedObject var manager: DeviceConnectionManager

    private var isSearching: Bool {
        if case .scanning = manager.state { return true }
        return false
    }

    var body: some View {
        #if SHARED_HOME_FLOW
        demonstrationConnection
        #else
        liveConnection
        #endif
    }

    @AppStorage(AppPreferences.demoConnectionKey) private var demoConnected = false

    private var demonstrationConnection: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72, weight: .light))
                .foregroundStyle(Palette.orange)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Text("양파카와 연결됐어요")
                    .font(.jua(size: 26))
                Text("이제 양파카와 함께할 준비가 됐어요.")
                    .font(.jua(size: 16))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                Text("양파카")
                Spacer()
                Text("연결됨").foregroundStyle(Palette.orange)
            }
            .font(.jua(size: 16))
            .padding(20)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            .padding(.top, 12)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Palette.cream)
        .foregroundStyle(Palette.ink)
        .navigationTitle("양파카 연결")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("attachment-connection-screen")
        .onAppear { demoConnected = true }
    }

    private var liveConnection: some View {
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
                if manager.state.isReady && manager.isLegacyNFCConnection {
                    Label("구형 NFC 전용 연결", systemImage: "info.circle")
                        .foregroundStyle(.orange)
                    Text("당근 신호를 받아 눈 표정과 먹는 소리로 반응합니다. 귀·팔·목 동작을 함께 사용하려면 ESP32에 통합 펌웨어를 적용해 주세요.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section {
                if isSearching {
                    HStack {
                        ProgressView()
                        Text("\(BluetoothGATT.preferredDeviceName)를 찾고 있어요")
                    }
                }
                if manager.discoveredDevices.isEmpty {
                    Text("기기의 전원을 켜고 BLE 광고가 켜져 있는지 확인해 주세요.")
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
                Text("주변 BLE 기기 · \(manager.discoveredDevices.count)개")
            } footer: {
                Text("\(BluetoothGATT.preferredDeviceName)를 발견하면 자동으로 연결합니다. 다른 기기를 사용하려면 목록에서 직접 선택해 주세요.")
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
