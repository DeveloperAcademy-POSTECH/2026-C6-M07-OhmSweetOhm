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

    // A UT: 스플래시 → 선택 → tutorial 이야기 → 연결 → 부착 → 첫 경험 → 구슬 안내
    // B UT: 인사 → 이름 짓기 → 전체 서사 9장 → 홈
    @State private var tutorialReentryPage = 0
    @State private var launchStage = UTLaunchStage.splash

    init() {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-return-onboarding") {
            _memoryStore = StateObject(wrappedValue: MemoryStore(
                defaults: UserDefaults(suiteName: "oso.return-tutorial-preview")!,
                records: [Memory(id: "return-tutorial-preview", date: .now, title: "처음 만난 날",
                    note: "오늘 갑자기 다른 세상에 떨어졌다. 나를 반겨주는 것 같았다.",
                    response: "함께한 기억", artwork: "SampleMemoryPhoto", isExample: true)]))
        }
#endif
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
#if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("--preview-return-onboarding") {
                            launchStage = .home
                        } else if ProcessInfo.processInfo.arguments.contains("--preview-attachment-guide") {
                            launchStage = .attachmentGuide
                        } else if ProcessInfo.processInfo.arguments.contains("--preview-tutorial") || ProcessInfo.processInfo.arguments.contains("--preview-tutorial-eyes") || ProcessInfo.processInfo.arguments.contains("--preview-tutorial-impact") {
                            launchStage = .tutorial
                        } else {
                            launchStage = .selection
                        }
#else
                        launchStage = .selection
#endif
                    }

                case .selection:
                    UTSelectionView(onStartA: {
                        tutorialReentryPage = 0
                        selectedUTMode = .a
                        hasCompletedUT = false
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedTutorialMemoryGuideKey)
                        UserDefaults.standard.set(true, forKey: AppPreferences.hasStartedTutorialKey)
                        launchStage = .tutorial
                    }, onStartB: {
                        selectedUTMode = .b
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasStartedTutorialKey)
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedBInteractionGuideKey)
                        UserDefaults.standard.set(false, forKey: AppPreferences.hasCompletedBFeedingIntroKey)
                        launchStage = .onboarding
                    }, onSkipOnboarding: skipOnboardingForDebug)

                case .tutorial:
                    TutorialOnboardingView(initialPage: tutorialPreviewPage, onBack: { launchStage = .selection }) {
                        if UserDefaults.standard.double(forKey: AppPreferences.firstMeetingDateKey) == 0 {
                            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: AppPreferences.firstMeetingDateKey)
                        }
                        launchStage = .tutorialConnection
                    }

                case .tutorialConnection:
                    TutorialConnectionView(onBack: {
                        tutorialReentryPage = 2
                        launchStage = .tutorial
                    }) { launchStage = .attachmentGuide }

                case .onboarding:
                    NamingOnboardingView(onBack: { launchStage = .selection }) {
                        launchStage = launchStage.next
                    }

                case .naming:
                    PetNamingView(onBack: { launchStage = .onboarding }) {
                        launchStage = launchStage.next
                    }

                case .story:
                    UTStoryView(onBack: { launchStage = .naming }, chapter: selectedUTMode == .b ? .fullStory : .introduction) {
                        if selectedUTMode == .b {
                            launchStage = .home
                        } else {
                            launchStage = launchStage.next
                        }
                    }

                case .attachmentGuide:
                    AttachmentGuideView(backgroundImageName: selectedUTMode == .a ? "TutorialSky" : "StoryFirstMeeting", onBack: { launchStage = selectedUTMode == .a ? .tutorialConnection : .story }, onAttached: {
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

    private var tutorialPreviewPage: Int {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-tutorial-eyes") { return 2 }
        if ProcessInfo.processInfo.arguments.contains("--preview-tutorial-impact") { return 1 }
#endif
        return tutorialReentryPage
    }

    private func skipOnboardingForDebug() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: AppPreferences.hasCompletedTutorialMemoryGuideKey)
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
