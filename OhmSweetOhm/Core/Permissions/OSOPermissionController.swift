import AVFoundation
import Combine
import Speech
import SwiftUI
import UIKit

@MainActor
final class OSOPermissionController: ObservableObject {
    static let shared = OSOPermissionController()
    @Published private(set) var camera = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var microphone = AVAudioApplication.shared.recordPermission
    @Published private(set) var speech = SFSpeechRecognizer.authorizationStatus()
    var canUseCamera: Bool { camera == .authorized }
    var needsAudioSettings: Bool { microphone == .denied || speech == .denied || speech == .restricted }

    func refresh() {
        camera = AVCaptureDevice.authorizationStatus(for: .video)
        microphone = AVAudioApplication.shared.recordPermission
        speech = SFSpeechRecognizer.authorizationStatus()
    }

    func requestCameraIfNeeded() async {
        refresh()
        if camera == .notDetermined { _ = await AVCaptureDevice.requestAccess(for: .video) }
        refresh()
    }
}

struct OSOOpenSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button("설정 열기") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(.borderedProminent)
        .tint(OSOColors.Orange.main)
    }
}

struct OSOPermissionSettingsView: View {
    @ObservedObject private var permissions = OSOPermissionController.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                LabeledContent("카메라", value: permissions.camera == .authorized ? "허용됨" : "허용 필요")
                LabeledContent("마이크", value: permissions.microphone == .granted ? "허용됨" : "허용 필요")
                LabeledContent("음성 인식", value: permissions.speech == .authorized ? "허용됨" : "허용 필요")
                Section {
                    Text("카메라는 양파카를 공간에 배치하고 손을 인식할 때, 마이크와 음성 인식은 말을 걸 때 사용해요. 권한 변경 후 앱으로 돌아오면 다시 확인해요.")
                    OSOOpenSettingsButton()
                }
            }
            .navigationTitle("권한")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .onAppear { permissions.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { permissions.refresh() }
            }
        }
    }
}
