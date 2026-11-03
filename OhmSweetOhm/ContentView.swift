// ContentView.swift
// 아이폰 부착 상태 또는 사용자의 명시적인 요청에 따라 AttachedMode를 표시합니다.
// NFC 당근 이벤트는 앱이 활성 상태이고 BLE 연결이 준비됐을 때만 Happy로 전달합니다.
// 하드웨어가 이미 동작한 이벤트는 다시 ESP32로 보내지 않아 중복 움직임을 막습니다.

import Combine
import SwiftUI
import UIKit

private enum EyeDisplayMode: Equatable {
    case normal
    case sensorTriggered
    case manualPreview

    var showsEyes: Bool { self != .normal }
}

struct ContentView: View {
    var onReset: () -> Bool = { false }
    var startsWithFeedingGuide = false
    var startsInAttachedMode = false
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.selectedUTModeKey) private var selectedUTMode = UTMode.a
    @AppStorage(AppPreferences.hasCompletedBFeedingIntroKey) private var hasCompletedBFeedingIntro = false
    @AppStorage(AppPreferences.hasCompletedBInteractionGuideKey) private var hasCompletedBInteractionGuide = false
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
    @State private var showsStoneReward = false
    @State private var recalledSnack: Seed?
    @State private var sessionMemorySnack: Seed?
    @State private var requestedFeedingSeedID: UUID?
    @State private var showsAttachmentGuide = false
    @State private var hasConsumedInitialAttachedMode = false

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
                    requestsPreparedSnackID: $requestedFeedingSeedID,
                    initiallyShowsFeedingGuide: startsWithFeedingGuide && !hasCompletedUT && !hasCompletedBFeedingIntro,
                    onShowEyes: requestAttachedMode,
                    onReset: onReset
                )
                .accessibilityHidden(showsAttachmentGuide || rewardSummary != nil || showsMemoryPrompt || showsStoneReward || recalledSnack != nil)
                .allowsHitTesting(!showsAttachmentGuide && !showsMemoryPrompt && !showsStoneReward && recalledSnack == nil)
            }

            if showsAttachmentGuide {
                AttachmentGuideView(showsStoryBackground: false, onRotated: finishAttachmentGuide)
                    .overlay(alignment: .topTrailing) {
                        Button("닫기", systemImage: "xmark") {
                            showsAttachmentGuide = false
                            requestPortraitOrientation()
                        }
                        .foregroundStyle(.white)
                        .padding(16)
                        .accessibilityIdentifier("close-attachment-guide")
                    }
            }

            if showsStoneReward {
                StoryStoneRewardView {
                    showsStoneReward = false
                    recalledSnack = sessionMemorySnack
                    if sessionMemorySnack == nil { completeBOnboarding() }
                }
            }

            if let recalledSnack {
                SeedStoryView(seed: recalledSnack, usesSharedMemoryTitle: true, onClose: {
                    completeBOnboarding()
                    self.recalledSnack = nil
                }, onFeed: {
                    guard seedStore.availableSeeds.contains(where: { $0.id == recalledSnack.id }) else { return }
                    completeBOnboarding()
                    self.recalledSnack = nil
                    requestedFeedingSeedID = recalledSnack.id
                })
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
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            if startsInAttachedMode && !hasConsumedInitialAttachedMode {
                hasConsumedInitialAttachedMode = true
                if eyeDisplayMode == .normal {
                    enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
                }
            } else {
                applyCurrentOrientation()
            }
        }
        .onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            guard scenePhase == .active, selectedUTMode == .b,
                  UIDevice.current.orientation == .portrait, eyeDisplayMode.showsEyes else { return }
            finishInteractionSession()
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
        guard let isAttached, !showsPostInteractionStory, !showsMemoryPrompt,
              !showsStoneReward, recalledSnack == nil, !showsAttachmentGuide else { return }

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

    private func requestAttachedMode() {
        guard eyeDisplayMode == .normal, !showsAttachmentGuide else { return }
        showsAttachmentGuide = true
        InterfaceOrientationCoordinator.shared.enableRotation()
    }

    private func finishAttachmentGuide() {
        guard showsAttachmentGuide, eyeDisplayMode == .normal else { return }
        showsAttachmentGuide = false
        enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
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
        if selectedUTMode == .b && !hasCompletedUT {
            let earned = snapshot.summary(current: seedStore.seeds).earned.filter { $0.consumedAt == nil }
            if let story = earned.last(where: { $0.source == .story }) {
                sessionMemorySnack = seedStore.prepareMemoryCarrot(from: story) ?? story
            } else {
                sessionMemorySnack = earned.last(where: { $0.snack == .carrot }) ?? earned.last
            }
            rewardSummary = nil
            showsStoneReward = true
            requestPortraitOrientation()
            return
        }
        if !hasShownPostInteractionStory && !hasCompletedUT {
            hasShownPostInteractionStory = true
            rewardSummary = nil
            showsPostInteractionStory = true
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

    private func completeBOnboarding() {
        guard selectedUTMode == .b else { return }
        hasCompletedBFeedingIntro = true
        hasCompletedBInteractionGuide = true
        hasCompletedUT = true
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
