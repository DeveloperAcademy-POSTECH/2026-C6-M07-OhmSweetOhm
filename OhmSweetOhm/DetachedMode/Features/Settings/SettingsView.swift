import SwiftUI

struct SettingsView: View {
    var connectedDeviceName: String? = nil
    var onConnectDeviceRequested: (() -> Void)? = nil
    var onClose: () -> Void
    var onHostSettings: () -> Void = {}
    var onStartInteraction: () -> Void = {}
    var onStartStep1: () -> Void = {}
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    @State private var showsResetConfirmation = false
    @State private var isResetting = false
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
                    #if SHARED_HOME_FLOW
                    Button(action: onShowOnboarding) {
                        Label("온보딩 보기", systemImage: "book")
                    }
                    .accessibilityIdentifier("showOnboardingButton")
                    #endif
                    Button("step1 : 인사→사진→이름 부르기→자유 발화", action: onStartStep1)
                        .accessibilityIdentifier("startStep1Button")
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
                Section {
                    Button("초기화", role: .destructive) { showsResetConfirmation = true }
                        .disabled(isResetting)
                        .accessibilityIdentifier("environment-settings-reset")
                } footer: {
                    Text("이름, 기억과 기록, 온보딩 진행 상태 및 기기 연결을 초기화하고 처음부터 다시 시작해요.")
                }
            }
            .navigationTitle("환경설정")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료", action: onClose) }
            }
        }
        .foregroundStyle(Palette.ink).tint(Palette.orange)
        .confirmationDialog("앱을 초기화할까요?", isPresented: $showsResetConfirmation, titleVisibility: .visible) {
            Button("초기화", role: .destructive) {
                guard !isResetting else { return }
                isResetting = true
                if !onReset() {
                    isResetting = false
                    permissions.errorMessage = "초기화하지 못했어요. 저장 공간을 확인하고 다시 시도해 주세요."
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("이름, 기억과 기록, 온보딩 진행 상태 및 기기 연결이 삭제돼요.")
        }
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
