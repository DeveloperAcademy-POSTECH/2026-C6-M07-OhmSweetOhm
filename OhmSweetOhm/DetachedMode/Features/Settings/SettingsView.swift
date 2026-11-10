import SwiftUI

struct SettingsView: View {
    var connectedDeviceName: String? = nil
    var onConnectDeviceRequested: (() -> Void)? = nil
    var onClose: () -> Void
    var onHostSettings: () -> Void = {}
    var onStartInteraction: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var permissions = SettingsPermissions()

    var body: some View {
        NavigationStack {
            Form {
                Section("양파카와 함께하기") {
                    Button(action: onStartInteraction) {
                        Label("함께 교감하기", systemImage: "heart")
                    }
                    .accessibilityIdentifier("startInteractionButton")
                    Button("이름 · 앱 설정", action: onHostSettings)
                    NavigationLink {
                        DeviceConnectionSettingsView(deviceName: connectedDeviceName,
                                                     onConnect: onConnectDeviceRequested, permissions: permissions)
                    } label: {
                        HStack {
                            Label("기기 연결", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            Text(connectedDeviceName == nil ? "연결 안 됨" : "연결됨")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("deviceConnectionSettings")
                }
                Section {
                    Toggle(isOn: Binding(get: { permissions.notificationsEnabled }, set: { value in
                        Task { await permissions.setNotificationsEnabled(value) }
                    })) { Label("알림 받기", systemImage: "bell") }
                    .disabled(permissions.requesting).accessibilityIdentifier("notificationsToggle")
                    if permissions.notifications == .denied {
                        Button("iPhone 설정에서 알림 허용", action: permissions.openSystemSettings)
                    }
                } header: { Text("알림") } footer: {
                    Text("양파카의 새로운 기억 소식을 받아보세요.")
                }
            }
            .navigationTitle("환경설정")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료", action: onClose) }
            }
        }
        .foregroundStyle(Palette.ink).tint(Palette.orange)
        .task { await permissions.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await permissions.refresh() } }
        }
        .alert("설정 안내", isPresented: Binding(get: { permissions.errorMessage != nil }, set: {
            if !$0 { permissions.errorMessage = nil }
        })) { Button("확인") { permissions.errorMessage = nil } }
        message: { Text(permissions.errorMessage ?? "") }
    }
}

private struct DeviceConnectionSettingsView: View {
    let deviceName: String?
    let onConnect: (() -> Void)?
    @ObservedObject var permissions: SettingsPermissions
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "antenna.radiowaves.left.and.right").font(.jua(size: 42, weight: .light))
                    .foregroundStyle(Palette.orange).frame(width: 92, height: 92)
                    .background(Palette.cream, in: RoundedRectangle(cornerRadius: 26))
                    .accessibilityHidden(true).padding(.top, 26)
                Text(deviceName ?? "연결된 기기가 없어요")
                    .font(.jua(size: 20, weight: .bold, design: .rounded))
                Text(onConnect == nil ? "기기 연결 기능을 준비하고 있어요." : "양파카의 전원을 켜고 가까이에 두세요.")
                    .font(.jua(size: 14)).foregroundStyle(Palette.ink.opacity(0.55))
                Button("기기 연결") { onConnect?() }
                    .padding(.horizontal, 34).padding(.vertical, 14).buttonStyle(OrangeButton())
                    .disabled(onConnect == nil).opacity(onConnect == nil ? 0.45 : 1)
                if permissions.bluetooth != .allowed {
                    Button(permissions.bluetooth == .denied ? "iPhone 설정에서 블루투스 허용" : "블루투스 허용") {
                        Task { await permissions.request(.bluetooth) }
                    }.font(.jua(size: 13)).disabled(permissions.requesting || permissions.bluetooth == .restricted)
                }
            }
            .multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity)
        }
        .background(.white).navigationTitle("기기 연결").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
