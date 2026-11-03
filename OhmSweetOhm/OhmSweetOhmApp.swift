// OhmSweetOhmApp.swift
// 앱이 시작될 때 BLE 연결 관리자와 표정 관리자를 한 번 만들고 화면에 전달합니다.
// @StateObject는 객체를 화면 갱신마다 새로 만들지 않도록 유지하고, environmentObject는 하위 화면에 공유합니다.
// 표정 요청은 BLE 연결이 준비됐을 때 전송하며, 화면 회전과 과거 돌봄 알림 정리도 여기서 시작합니다.

//
//  OhmSweetOhmApp.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI
import UserNotifications

@main
struct OhmSweetOhmApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var deviceConnectionManager: DeviceConnectionManager
    @StateObject private var emotionPresentationController: EmotionPresentationController
    @StateObject private var seedStore = SeedStore()
    @StateObject private var characterAssets = CharacterAssetStore()
    @StateObject private var homeGarden = HomeGardenStore()
    // A UT: splash → selection → greeting → naming → story → attachment guide → home, on every launch.
    @State private var launchStage = UTLaunchStage.splash

    init() {
        let deviceConnectionManager = DeviceConnectionManager()
        _deviceConnectionManager = StateObject(wrappedValue: deviceConnectionManager)
        _emotionPresentationController = StateObject(
            wrappedValue: EmotionPresentationController(
                onExpressionRequested: { [weak deviceConnectionManager] request in
#if DEBUG
                    print("[ExpressionBLE] callback request=\(request) ready=\(deviceConnectionManager?.state.isReady == true)")
#endif
                    guard deviceConnectionManager?.state.isReady == true else { return }
                    deviceConnectionManager?.send(request)
                }
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch launchStage {
                case .splash:
                    SplashView { launchStage = launchStage.next }
                case .selection:
                    UTSelectionView { launchStage = launchStage.next }
                case .onboarding:
                    NamingOnboardingView { launchStage = launchStage.next }
                case .naming:
                    PetNamingView { launchStage = launchStage.next }
                case .story:
                    UTStoryView { launchStage = launchStage.next }
                case .attachmentGuide:
                    AttachmentGuideView { launchStage = launchStage.next }
                case .home:
                    ContentView()
                }
            }
                .environmentObject(deviceConnectionManager)
                .environmentObject(emotionPresentationController)
                .environmentObject(seedStore)
                .environmentObject(characterAssets)
                .environmentObject(homeGarden)
                .task {
                    updateOrientation()
                    // Cancel reminders scheduled by the removed farm features.
                    let center = UNUserNotificationCenter.current()
                    let identifiers = ["care.harvest", "care.hunger"]
                    center.removePendingNotificationRequests(withIdentifiers: identifiers)
                    center.removeDeliveredNotifications(withIdentifiers: identifiers)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { updateOrientation() }
                }
                .onChange(of: launchStage) { _, _ in
                    updateOrientation()
                }
        }
    }

    private func updateOrientation() {
        if launchStage != .home && launchStage != .attachmentGuide {
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else {
            InterfaceOrientationCoordinator.shared.enableRotation()
        }
    }
}
