// ContentView.swift
// 가로에서는 AttachedMode를 표시하고, 세로 화면은 비워 둡니다.
// NFC 당근 이벤트는 앱이 활성 상태이고 BLE 연결이 준비됐을 때만 Happy로 전달합니다.
// 하드웨어가 이미 동작한 이벤트는 다시 ESP32로 보내지 않아 중복 움직임을 막습니다.

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height {
                attachedMode
            } else {
                Color.clear
#if DEBUG
                    .overlay(alignment: .topTrailing) {
                        Button("가로 화면으로 돌리기", systemImage: "rotate.right") {
                            InterfaceOrientationCoordinator.shared.enableRotation(preferredOrientation: .landscapeRight)
                        }
                        .font(.caption.bold())
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("debug-open-attached-mode")
                        .padding(12)
                    }
#endif
            }
        }
        // Keyboard presentation must not change the mode by shrinking the content height.
        .ignoresSafeArea(.keyboard)
    }

    private var attachedMode: some View {
        EmotionControlView()
            .onReceive(deviceConnectionManager.carrotEvents) { _ in
                guard scenePhase == .active, deviceConnectionManager.state.isReady else { return }
                // ESP32 already performs the body motion; do not echo it back.
                presentationController.presentCareEmotion(.happy, fromHardware: true)
            }
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
    }
}

#Preview {
    ContentView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(EmotionPresentationController())
}
