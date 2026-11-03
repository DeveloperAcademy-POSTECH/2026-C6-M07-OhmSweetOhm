// ContentView.swift
// 아이폰 부착 상태 또는 사용자의 명시적인 요청에 따라 AttachedMode를 표시합니다.
// NFC 당근 이벤트는 앱이 활성 상태이고 BLE 연결이 준비됐을 때만 Happy로 전달합니다.
// 하드웨어가 이미 동작한 이벤트는 다시 ESP32로 보내지 않아 중복 움직임을 막습니다.

import Combine
import SwiftUI

private enum EyeDisplayMode: Equatable {
    case normal
    case sensorTriggered
    case manualPreview

    var showsEyes: Bool { self != .normal }
}

struct ContentView: View {
    var onReset: () -> Bool = { false }
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @State private var sessionSnapshot: InteractionSessionSnapshot?
    @State private var rewardSummary: InteractionRewardSummary?
    @State private var requestsRefrigerator = false
    @State private var requestsSnackHistory = false
    @State private var requestsFeedingTutorialAfterHistory = false
    @State private var showsMemoryPrompt = false
    @State private var eyeDisplayMode = EyeDisplayMode.normal
    @State private var orientationErrorMessage: String?
    @State private var showsPostInteractionStory = false
    @State private var hasShownPostInteractionStory = false

    var body: some View {
        ZStack {
            if showsPostInteractionStory {
                UTStoryView(chapter: .afterInteraction) {
                    showsPostInteractionStory = false
                    showsMemoryPrompt = true
                    requestPortraitOrientation()
                }
            } else if eyeDisplayMode.showsEyes {
                attachedMode
            } else {
                HomeView(
                    requestsRefrigerator: $requestsRefrigerator,
                    requestsSnackHistory: $requestsSnackHistory,
                    requestsFeedingTutorialAfterHistory: $requestsFeedingTutorialAfterHistory,
                    onShowEyes: enterManualPreview,
                    onReset: onReset
                )
                .accessibilityHidden(rewardSummary != nil || showsMemoryPrompt)
                .allowsHitTesting(!showsMemoryPrompt)
            }

            if showsMemoryPrompt {
                StoryMemoryPromptView(onClose: {
                    showsMemoryPrompt = false
                }, onOpenHistory: {
                    showsMemoryPrompt = false
                    requestsFeedingTutorialAfterHistory = true
                    requestsSnackHistory = true
                })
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
        // @Published immediately sends the manager's current value when this
        // view appears, then every decoded BLE attachment notification.
        .onReceive(deviceConnectionManager.$isPhoneAttached) { isAttached in
            handlePhoneAttachmentChange(isAttached)
        }
        .onAppear {
            applyCurrentOrientation()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                applyCurrentOrientation()
            }
        }
        .alert(
            "화면 방향을 전환하지 못했어요",
            isPresented: Binding(
                get: { orientationErrorMessage != nil },
                set: { if !$0 { orientationErrorMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) { orientationErrorMessage = nil }
        } message: {
            Text(orientationErrorMessage ?? "기기를 직접 회전해 주세요.")
        }
        // Keyboard presentation must not change the mode by shrinking the content height.
        .ignoresSafeArea(.keyboard)
    }

    private var attachedMode: some View {
        EmotionControlView()
            .overlay(alignment: .topTrailing) {
                if eyeDisplayMode == .manualPreview {
                    Button("눈 화면 닫기", systemImage: "xmark") {
                        exitManualPreview()
                    }
                    .font(.callout.bold())
                    .foregroundStyle(Colors.Text.onColor)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(.black.opacity(0.56), in: Capsule())
                    .padding(12)
                    .accessibilityIdentifier("close-manual-eye-preview")
                } else if eyeDisplayMode == .sensorTriggered {
                    // Keep the original recovery route available when the
                    // attachment sensor cannot end the session on its own.
                    Button("세로모드로 돌리기", systemImage: "rotate.left") {
                        finishInteractionSession()
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(Colors.Orange.main)
                    .padding(12)
                    .accessibilityIdentifier("debug-return-to-portrait")
                }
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

    private func handlePhoneAttachmentChange(_ isAttached: Bool?) {
        guard let isAttached, !showsPostInteractionStory, !showsMemoryPrompt else { return }

        if isAttached {
            if eyeDisplayMode == .manualPreview {
                eyeDisplayMode = .sensorTriggered
                return
            }
            guard eyeDisplayMode == .normal else { return }
            enterEyes(mode: .sensorTriggered)
        } else if eyeDisplayMode == .sensorTriggered {
            finishInteractionSession()
        }
    }

    private func enterManualPreview() {
        guard eyeDisplayMode == .normal else { return }
        enterEyes(mode: .manualPreview)
    }

    private func enterEyes(mode: EyeDisplayMode) {
        guard mode.showsEyes else { return }
        sessionSnapshot = InteractionSessionSnapshot(seeds: seedStore.seeds)
        rewardSummary = nil
        eyeDisplayMode = mode
        requestLandscapeOrientation()
    }

    private func exitManualPreview() {
        guard eyeDisplayMode == .manualPreview else { return }

        if deviceConnectionManager.isPhoneAttached == true {
            eyeDisplayMode = .sensorTriggered
        } else {
            finishInteractionSession()
        }
    }

    private func finishInteractionSession() {
        guard eyeDisplayMode.showsEyes, let snapshot = sessionSnapshot else { return }

        // Consume the snapshot before publishing the summary so duplicate
        // DETACHED notifications cannot finish the same session twice.
        sessionSnapshot = nil
        eyeDisplayMode = .normal
        if !hasShownPostInteractionStory && !hasCompletedUT {
            hasShownPostInteractionStory = true
            showsPostInteractionStory = true
            rewardSummary = nil
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else {
            rewardSummary = snapshot.summary(current: seedStore.seeds)
            requestPortraitOrientation()
        }
    }

    private func applyCurrentOrientation() {
        if showsPostInteractionStory {
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else if eyeDisplayMode.showsEyes {
            requestLandscapeOrientation()
        } else {
            InterfaceOrientationCoordinator.shared.enableRotation()
        }
    }

    private func requestLandscapeOrientation() {
        InterfaceOrientationCoordinator.shared.lockLandscape(
            preferredOrientation: .landscapeRight,
            onFailure: handleOrientationFailure
        )
    }

    private func requestPortraitOrientation() {
        InterfaceOrientationCoordinator.shared.enableRotation(
            preferredOrientation: .portrait,
            onFailure: handleOrientationFailure
        )
    }

    private func handleOrientationFailure(_ error: Error) {
        orientationErrorMessage = "기기를 직접 회전해 주세요.\n\(error.localizedDescription)"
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
