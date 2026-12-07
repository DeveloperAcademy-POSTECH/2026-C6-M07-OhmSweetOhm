import SwiftUI

struct SettingsView: View {
    var connectedDeviceName: String? = nil
    var onConnectDeviceRequested: (() -> Void)? = nil
    var onClose: () -> Void
    var onHostSettings: () -> Void = {}
    var onStartInteraction: () -> Void = {}
    var onStartFreeInteraction: () -> Void = {}
    var onStartWatchControl: () -> Void = {}
    var onStartStep1: () -> Void = {}
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    @EnvironmentObject private var device: DeviceConnectionManager
    @State private var showsResetConfirmation = false
    @State private var isResetting = false
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var permissions = SettingsPermissions()

    var body: some View {
        NavigationStack {
            Form {
                Section("양파카와 함께하기") {
                    Button(action: onStartInteraction) {
                        Label("인터렉션 모드", systemImage: "heart")
                    }
                    .accessibilityIdentifier("startInteractionButton")
                    #if SHARED_HOME_FLOW
                    Button(action: onShowOnboarding) {
                        Label("온보딩 보기", systemImage: "book")
                    }
                    .accessibilityIdentifier("showOnboardingButton")
                    #endif
                    Button(action: onStartWatchControl) {
                        Label("워치로 컨트롤", systemImage: "applewatch")
                    }
                    .accessibilityIdentifier("startWatchControlButton")
                    Button("step1 : 인사→사진→이름 부르기→자유 발화", action: onStartStep1)
                        .accessibilityIdentifier("startStep1Button")
                    Button("이름 · 앱 설정", action: onHostSettings)
                    NavigationLink {
                        ConnectionView(manager: device)
                    } label: {
                        HStack {
                            Label("기기 연결", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            Text(device.state.isReady ? "연결됨" : "연결 안 됨")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("deviceConnectionSettings")
                }
                #if PHOTO_QR_AUTO_UPLOAD
                Section("사진 전달") {
                    NavigationLink {
                        PhotoQRSettingsView()
                    } label: {
                        Label("사진관 자동 전송", systemImage: "qrcode")
                    }
                    .accessibilityIdentifier("photoQRSettings")
                }
                #endif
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
