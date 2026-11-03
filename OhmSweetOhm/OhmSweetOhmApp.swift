// OhmSweetOhmApp.swift
// 앱 시작 시 공통 관리자를 생성하고 A UT 화면 흐름을 구성합니다.
// 온보딩과 서사는 세로로 고정하고, 부착 안내부터 회전을 허용합니다.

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
    @State private var homeGarden = HomeGardenStore()
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @State private var sessionID = UUID()

    // A UT: 스플래시 → 선택 → 인사 → 이름 짓기 → 서사 → 부착 안내 → 홈
    @State private var launchStage = UTLaunchStage.splash

    init() {
        let deviceConnectionManager = DeviceConnectionManager()
        _deviceConnectionManager = StateObject(
            wrappedValue: deviceConnectionManager
        )
        _emotionPresentationController = StateObject(
            wrappedValue: EmotionPresentationController(
                onExpressionRequested: { [weak deviceConnectionManager] request in
#if DEBUG
                    print("[ExpressionBLE] callback request=\(request) ready=\(deviceConnectionManager?.state.isReady == true)")
#endif
                    guard deviceConnectionManager?.state.isReady == true else {
                        return
                    }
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
                    SplashView {
                        launchStage = hasCompletedUT ? .home : .selection
                    }

                case .selection:
                    UTSelectionView {
                        launchStage = launchStage.next
                    }

                case .onboarding:
                    NamingOnboardingView {
                        launchStage = launchStage.next
                    }

                case .naming:
                    PetNamingView {
                        launchStage = launchStage.next
                    }

                case .story:
                    UTStoryView {
                        launchStage = launchStage.next
                    }

                case .attachmentGuide:
                    AttachmentGuideView {
                        launchStage = launchStage.next
                    }

                case .home:
                    ContentView(onReset: resetApp)
                }
            }
            .id(sessionID)
            .environmentObject(deviceConnectionManager)
            .environmentObject(emotionPresentationController)
            .environmentObject(seedStore)
            .environmentObject(characterAssets)
            .environmentObject(homeGarden)
            .task {
                updateOrientation()

                // 제거된 농장 기능에서 예약한 알림을 정리합니다.
                let center = UNUserNotificationCenter.current()
                let identifiers = ["care.harvest", "care.hunger"]
                center.removePendingNotificationRequests(
                    withIdentifiers: identifiers
                )
                center.removeDeliveredNotifications(
                    withIdentifiers: identifiers
                )
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    updateOrientation()
                }
            }
            .onChange(of: launchStage) { _, _ in
                updateOrientation()
            }
        }
    }

    private func resetApp() -> Bool {
        guard seedStore.resetAll() else { return false }
        deviceConnectionManager.forgetDevice()
        emotionPresentationController.stop(reason: "app_reset")
        AppPreferences.reset()
        homeGarden.scene?.setActive(false, reduceMotion: true)
        homeGarden.presentationScene?.setActive(false, reduceMotion: true)
        homeGarden = HomeGardenStore()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        launchStage = .splash
        sessionID = UUID()
        updateOrientation()
        return true
    }

    private func updateOrientation() {
        if launchStage != .home && launchStage != .attachmentGuide {
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else {
            InterfaceOrientationCoordinator.shared.enableRotation()
        }
    }
}