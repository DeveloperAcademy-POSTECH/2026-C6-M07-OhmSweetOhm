// OhmSweetOhmApp.swift
// 앱 시작 시 공통 관리자를 생성하고 선택한 UT 모드의 화면 흐름을 구성합니다.
// 일반 화면은 세로로 고정하고, 부착 스위치 또는 설정의 수동 요청으로 가로 전환합니다.

import SwiftUI
import UserNotifications

@main
struct OhmSweetOhmApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var deviceConnectionManager: DeviceConnectionManager
    @StateObject private var emotionPresentationController: EmotionPresentationController
    @StateObject private var seedStore = SeedStore()
    @StateObject private var memoryStore = MemoryStore()
    @StateObject private var diaryService = ObservationDiaryService()
    @StateObject private var characterAssets = CharacterAssetStore()
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.selectedUTModeKey) private var selectedUTMode = UTMode.a
    @State private var sessionID = UUID()
    @State private var startsInAttachedMode = false
    @State private var startsInManualPreview = false

    // A UT: 스플래시 → 선택 → 인사 → 이름 짓기 → 서사 → 부착 안내 → 홈
    // B UT: 인사 → 이름 짓기 → 전체 서사 9장 → 홈
    @State private var launchStage = UTLaunchStage.splash

    init() {
        DiaryFlowAudit.record("app_started", fields: ["build": "diary-no-count-20261110-v6"])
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
                    UTSelectionView(onStartA: {
                        selectedUTMode = .a
                        launchStage = .onboarding
                    }, onStartB: {
                        selectedUTMode = .b
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedBInteractionGuideKey)
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedBFeedingIntroKey)
                        launchStage = .onboarding
                    }, onSkipOnboarding: skipOnboardingForDebug)

                case .onboarding:
                    NamingOnboardingView {
                        launchStage = launchStage.next
                    }

                case .naming:
                    PetNamingView {
                        launchStage = launchStage.next
                    }

                case .story:
                    UTStoryView(chapter: selectedUTMode == .b ? .fullStory : .introduction) {
                        if selectedUTMode == .b {
                            launchStage = .home
                        } else {
                            launchStage = launchStage.next
                        }
                    }

                case .attachmentGuide:
                    AttachmentGuideView(onAttached: {
                        startsInAttachedMode = true
                        launchStage = launchStage.next
                    }, onDebugPreview: {
                        startsInManualPreview = true
                        launchStage = launchStage.next
                    })

                case .home:
                    ContentView(onReset: resetApp,
                                startsInAttachedMode: startsInAttachedMode,
                                startsInManualPreview: startsInManualPreview)
                }
            }
            .id(sessionID)
            .environmentObject(deviceConnectionManager)
            .environmentObject(emotionPresentationController)
            .environmentObject(seedStore)
            .environmentObject(memoryStore)
            .environmentObject(diaryService)
            .task { memoryStore.connect(to: seedStore) }
            .environmentObject(characterAssets)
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
                    updateOrientation()
                }
            }
            .onChange(of: launchStage) { _, _ in
                updateOrientation()
            }
        }
    }

    private func skipOnboardingForDebug() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: AppPreferences.hasCompletedNamingKey)
        defaults.set(true, forKey: AppPreferences.hasCompletedBInteractionGuideKey)
        defaults.set(true, forKey: AppPreferences.hasCompletedBFeedingIntroKey)
        if defaults.double(forKey: AppPreferences.firstMeetingDateKey) == 0 {
            defaults.set(Date.now.timeIntervalSince1970, forKey: AppPreferences.firstMeetingDateKey)
        }
        hasCompletedUT = true
        startsInAttachedMode = false
        startsInManualPreview = false
        launchStage = .home
    }

    private func resetApp() -> Bool {
        guard memoryStore.resetAll(), seedStore.resetAll() else { return false }
        diaryService.cancelAll()
        deviceConnectionManager.forgetDevice()
        emotionPresentationController.stop(reason: "app_reset")
        AppPreferences.reset()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        launchStage = .splash
        startsInAttachedMode = false
        startsInManualPreview = false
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
