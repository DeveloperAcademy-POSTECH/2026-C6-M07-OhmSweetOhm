// ContentView.swift
// 가로에서는 AttachedMode, 세로에서는 DetachedMode의 홈을 표시합니다.
// NFC 당근 이벤트는 앱이 활성 상태이고 BLE 연결이 준비됐을 때만 Happy로 전달합니다.
// 하드웨어가 이미 동작한 이벤트는 다시 ESP32로 보내지 않아 중복 움직임을 막습니다.

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @State private var sessionSnapshot: InteractionSessionSnapshot?
    @State private var rewardSummary: InteractionRewardSummary?
    @State private var requestsRefrigerator = false
    @State private var forcesPortrait = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if geometry.size.width > geometry.size.height && !forcesPortrait && rewardSummary == nil {
                    attachedMode
                        .onAppear { sessionSnapshot = InteractionSessionSnapshot(seeds: seedStore.seeds) }
                } else {
                    HomeView(requestsRefrigerator: $requestsRefrigerator)
                        .accessibilityHidden(rewardSummary != nil)
                }
                if let rewardSummary {
                    InteractionRewardView(summary: rewardSummary, onClose: {
                        self.rewardSummary = nil
                    }, onOpenRefrigerator: {
                        self.rewardSummary = nil
                        requestsRefrigerator = true
                    })
                }
            }
            .onChange(of: geometry.size.width > geometry.size.height) { _, landscape in
                if !landscape { forcesPortrait = false }
            }
        }
        // Keyboard presentation must not change the mode by shrinking the content height.
        .ignoresSafeArea(.keyboard)
    }

    private var attachedMode: some View {
        EmotionControlView()
            // Temporary control for testing the attached-to-portrait reward flow.
            .overlay(alignment: .topTrailing) {
                Button("세로모드로 돌리기", systemImage: "rotate.left") {
                    let snapshot = sessionSnapshot ?? InteractionSessionSnapshot(seeds: seedStore.seeds)
                    rewardSummary = snapshot.summary(current: seedStore.seeds)
                    forcesPortrait = true
                    InterfaceOrientationCoordinator.shared.enableRotation(preferredOrientation: .portrait)
                }
                .font(.caption.bold())
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .padding(12)
                .accessibilityIdentifier("debug-return-to-portrait")
            }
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
        .environmentObject(SeedStore())
        .environmentObject(CharacterAssetStore())
        .environmentObject(HomeGardenStore())
}
