// ContentView.swift
// 눈 화면과 앱 공통 이벤트를 연결합니다.
// NFC 당근 이벤트는 앱이 활성 상태이고 BLE 연결이 준비됐을 때만 Happy로 전달합니다.
// 하드웨어가 이미 동작한 이벤트는 다시 ESP32로 보내지 않아 중복 움직임을 막습니다.

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController

    var body: some View {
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
