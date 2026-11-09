import SwiftUI
import Combine
import AVFoundation
import CoreBluetooth
import UserNotifications

enum SettingsPermission: String, CaseIterable, Identifiable {
    case camera, microphone, bluetooth
    var id: Self { self }
    var title: String {
        switch self { case .camera: "카메라"; case .microphone: "마이크"; case .bluetooth: "블루투스" }
    }
    var icon: String {
        switch self { case .camera: "camera"; case .microphone: "mic"; case .bluetooth: "antenna.radiowaves.left.and.right" }
    }
}

enum PermissionAccess: String {
    case notRequested = "허용 전", allowed = "허용됨", denied = "허용 안 됨", restricted = "제한됨"
}

/// OS permission presentation only; no recording, scanning, pairing, or notification delivery.
@MainActor
final class SettingsPermissions: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var camera: PermissionAccess = .notRequested
    @Published private(set) var microphone: PermissionAccess = .notRequested
    @Published private(set) var bluetooth: PermissionAccess = .notRequested
    @Published private(set) var notifications: PermissionAccess = .notRequested
    @Published private(set) var notificationsEnabled = UserDefaults.standard.bool(forKey: "yangpaca.settings.notificationsEnabled")
    @Published private(set) var requesting = false
    @Published var errorMessage: String?
    private var central: CBCentralManager?

    func access(_ permission: SettingsPermission) -> PermissionAccess {
        switch permission { case .camera: camera; case .microphone: microphone; case .bluetooth: bluetooth }
    }

    func refresh() async {
        camera = Self.mediaAccess(AVCaptureDevice.authorizationStatus(for: .video))
        microphone = Self.mediaAccess(AVCaptureDevice.authorizationStatus(for: .audio))
        switch CBManager.authorization {
        case .allowedAlways: bluetooth = .allowed
        case .denied: bluetooth = .denied
        case .restricted: bluetooth = .restricted
        case .notDetermined: bluetooth = .notRequested
        @unknown default: bluetooth = .notRequested
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: notifications = .allowed
        case .denied: notifications = .denied
        case .notDetermined: notifications = .notRequested
        @unknown default: notifications = .notRequested
        }
        if notifications == .denied { saveNotificationPreference(false) }
    }

    func request(_ permission: SettingsPermission) async {
        guard !requesting else { return }
        if access(permission) == .denied { openSystemSettings(); return }
        guard access(permission) == .notRequested else { return }
        requesting = true
        defer { requesting = false }
        switch permission {
        case .camera: _ = await AVCaptureDevice.requestAccess(for: .video)
        case .microphone: _ = await AVCaptureDevice.requestAccess(for: .audio)
        case .bluetooth:
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionShowPowerAlertKey: false])
        }
        await refresh()
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        guard !requesting else { return }
        guard enabled else { saveNotificationPreference(false); return }
        requesting = true
        defer { requesting = false }
        await refresh()
        if notifications == .denied { openSystemSettings(); return }
        do {
            let granted: Bool
            if notifications == .allowed { granted = true }
            else {
                granted = try await UNUserNotificationCenter.current()
                    .requestAuthorization(options: [.alert, .badge, .sound])
            }
            saveNotificationPreference(granted)
            await refresh()
        } catch {
            errorMessage = "알림 권한을 요청하지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor [weak self] in await self?.refresh() }
    }

    private func saveNotificationPreference(_ enabled: Bool) {
        notificationsEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "yangpaca.settings.notificationsEnabled")
    }
    private static func mediaAccess(_ status: AVAuthorizationStatus) -> PermissionAccess {
        switch status {
        case .authorized: .allowed
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notRequested
        @unknown default: .notRequested
        }
    }
}
