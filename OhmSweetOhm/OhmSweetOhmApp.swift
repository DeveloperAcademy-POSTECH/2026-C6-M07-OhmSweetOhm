// OhmSweetOhmApp.swift
// 앱 시작 시 공통 관리자를 생성하고 양파카 튜토리얼의 화면 흐름을 구성합니다.
// 일반 화면은 세로로 고정하고, 부착 스위치 또는 설정의 수동 요청으로 가로 전환합니다.

import SwiftUI
import UserNotifications

@main
struct OhmSweetOhmApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var watchRemote: WatchRemoteReceiver
    @StateObject private var deviceConnectionManager: DeviceConnectionManager
    @StateObject private var emotionPresentationController: EmotionPresentationController
    @StateObject private var seedStore = SeedStore()
    @StateObject private var memoryStore = MemoryStore()
    @StateObject private var diaryService = ObservationDiaryService()
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @State private var sessionID = UUID()
    @State private var startsInAttachedMode = false

    // 온보딩 보기 → 양파카 튜토리얼 → 연결 → 부착 → 첫 경험 → 구슬 안내
    @State private var tutorialReentryPage = 0
    @State private var launchStage = OnboardingLaunchStage.splash

    init() {
        #if SHARED_HOME_FLOW && !ONBOARDING_FIRST
        Self.prepareHomeLaunch()
        #endif
        DiaryFlowAudit.record("app_started", fields: ["build": "diary-no-count-20261110-v6"])
        let deviceConnectionManager = DeviceConnectionManager()
        _deviceConnectionManager = StateObject(
            wrappedValue: deviceConnectionManager
        )
        let presentationController = EmotionPresentationController(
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
        _emotionPresentationController = StateObject(wrappedValue: presentationController)
        _watchRemote = StateObject(wrappedValue: WatchRemoteReceiver(
            presentation: presentationController, device: deviceConnectionManager))
    }

    private var previewWithoutConnection: (() -> Void)? {
        #if ONBOARDING_FIRST
        return {
            startsInAttachedMode = true
            launchStage = .home
        }
        #else
        return nil
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch launchStage {
                case .splash:
                    SplashView {
                        #if SHARED_HOME_FLOW && !ONBOARDING_FIRST
                        launchStage = .home
                        #else
                        beginTutorial()
                        #endif
                    }

                case .tutorial:
                    TutorialOnboardingView(initialPage: tutorialReentryPage) {
                        if UserDefaults.standard.double(forKey: AppPreferences.firstMeetingDateKey) == 0 {
                            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: AppPreferences.firstMeetingDateKey)
                        }
                        launchStage = .tutorialConnection
                    }

                case .tutorialConnection:
                    TutorialConnectionView(onBack: {
                        tutorialReentryPage = 2
                        launchStage = .tutorial
                    }, onPreviewWithoutConnection: previewWithoutConnection) { launchStage = .attachmentGuide }

                case .attachmentGuide:
                    AttachmentGuideView(backgroundImageName: "TutorialSky",
                        onBack: { launchStage = .tutorialConnection }, onAttached: {
                            startsInAttachedMode = true
                            launchStage = .home
                        })

                case .home:
                    ContentView(onReset: resetApp, onShowOnboarding: beginTutorial,
                                startsInAttachedMode: startsInAttachedMode)
                }
            }
            .id(sessionID)
            .environmentObject(watchRemote)
            .environmentObject(deviceConnectionManager)
            .environmentObject(emotionPresentationController)
            .environmentObject(seedStore)
            .environmentObject(memoryStore)
            .environmentObject(diaryService)
            .task { memoryStore.connect(to: seedStore) }
            .task {
                DeviceSoundPolicy.shared.start()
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
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--diary-guardrail-diagnosis") {
                    await DiaryDeviceProbe.diagnoseGuardrails()
                }
                if ProcessInfo.processInfo.arguments.contains("--diary-prompt-compare") {
                    await DiaryDeviceProbe.comparePlainPrompts()
                }
                if ProcessInfo.processInfo.arguments.contains("--diary-audit-sample") {
                    await DiaryDeviceProbe.run(shortPrompt: false)
                }
                if ProcessInfo.processInfo.arguments.contains("--diary-audit-short-samples") {
                    await DiaryDeviceProbe.run(shortPrompt: true)
                }
                #endif
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    DeviceSoundPolicy.shared.start()
                    updateOrientation()
                } else {
                    DeviceSoundPolicy.shared.suspend()
                }
            }
            .onChange(of: launchStage) { _, _ in
                updateOrientation()
            }
        }
    }

    private static func prepareHomeLaunch() {
        // 일반 교감은 바로 사용하고, 온보딩은 설정에서 요청할 때 시작합니다.
        UserDefaults.standard.set(true, forKey: AppPreferences.hasCompletedUTKey)
        UserDefaults.standard.set(false, forKey: AppPreferences.hasStartedTutorialKey)
        UserDefaults.standard.set(true, forKey: AppPreferences.hasCompletedTutorialMemoryGuideKey)
    }

    private func beginTutorial() {
        startsInAttachedMode = false
        tutorialReentryPage = 0
        hasCompletedUT = false
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishIDKey)
        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedTutorialMemoryGuideKey)
        UserDefaults.standard.set(true, forKey: AppPreferences.hasStartedTutorialKey)
        launchStage = .tutorial
    }

    private func resetApp() -> Bool {
        guard memoryStore.resetAll(), seedStore.resetAll() else { return false }
        diaryService.cancelAll()
        #if PHOTO_QR_AUTO_UPLOAD
        PhotoQRUploadService.shared.resetLocalConnection()
        #endif
        deviceConnectionManager.forgetDevice()
        emotionPresentationController.stop(reason: "app_reset")
        AppPreferences.reset()
        #if SHARED_HOME_FLOW && !ONBOARDING_FIRST
        Self.prepareHomeLaunch()
        #endif
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        launchStage = .splash
        startsInAttachedMode = false
        sessionID = UUID()
        updateOrientation()
        return true
    }

    private func updateOrientation() {
        // ContentView owns the orientation while home/AttachedMode is visible.
        guard launchStage != .home else { return }
        InterfaceOrientationCoordinator.shared.lockPortrait()
    }
}
