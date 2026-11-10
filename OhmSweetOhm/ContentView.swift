// ContentView.swift
// 아이폰 부착 상태 또는 사용자의 명시적인 요청에 따라 AttachedMode를 표시합니다.
// NFC UID를 확인하고 창고의 가장 오래된 간식을 예약한 뒤 저장된 감정을 전달합니다.
// 본체 수락 응답 이후 소비를 확정하며, 화면 표정은 본체에 재전송하지 않습니다.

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
    var startsWithFeedingGuide = false
    var startsInAttachedMode = false
    var startsInManualPreview = false
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.selectedUTModeKey) private var selectedUTMode = UTMode.a
    @AppStorage(AppPreferences.hasCompletedBFeedingIntroKey) private var hasCompletedBFeedingIntro = false
    @AppStorage(AppPreferences.hasCompletedBInteractionGuideKey) private var hasCompletedBInteractionGuide = false
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @State private var nfcFeedingMessage: String?
    @State private var showsNFCRecovery = false
    @State private var sessionSnapshot: InteractionSessionSnapshot?
    @State private var observationTranscript = AttachedObservationTranscript()
    @State private var observationSessionID = UUID()
    @State private var observationDraft: AttachedObservationDraft?
    @State private var requestsRefrigerator = false
    @State private var requestsSnackHistory = false
    @State private var requestsFeedingTutorialAfterHistory = false
    @State private var showsMemoryPrompt = false
    @State private var showsOnboardingSnackError = false
    @State private var aSessionStoryID: UUID?
    @State private var aSessionEatenCarrotID: UUID?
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
                    onPreviewEyes: requestManualPreview,
                    onReset: onReset
                )
                .environment(\.decorativeScenesPaused, showsAttachmentGuide || showsMemoryPrompt || showsStoneReward || recalledSnack != nil)
                .accessibilityHidden(showsAttachmentGuide || showsMemoryPrompt || showsStoneReward || recalledSnack != nil)
                .allowsHitTesting(!showsAttachmentGuide && !showsMemoryPrompt && !showsStoneReward && recalledSnack == nil)
            }

            if showsAttachmentGuide {
                AttachmentGuideView(showsStoryBackground: false, onAttached: finishAttachmentGuide,
                                    onDebugPreview: requestManualPreview)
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
                StoryStoneRewardView(closeLabel: hasCompletedUT ? "닫고 홈으로 돌아가기" : "기억이 담긴 간식 보기") {
                    showsStoneReward = false
                    if !hasCompletedUT {
                        recalledSnack = sessionMemorySnack
                        if sessionMemorySnack == nil { completeBOnboarding() }
                    }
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
                    if let storyID = aSessionStoryID {
                        guard seedStore.prepareAConversationMemory(storyID: storyID,
                                                                   eatenCarrotID: aSessionEatenCarrotID) != nil else {
                            showsOnboardingSnackError = true
                            return
                        }
                    }
                    guard seedStore.prepareAHandOnboardingHistory() != nil else {
                        showsOnboardingSnackError = true
                        return
                    }
                    showsMemoryPrompt = false
                    requestsFeedingTutorialAfterHistory = true
                    requestsSnackHistory = true
                })
            }

        }
        // @Published immediately sends the manager's current value when this
        // view appears, then every decoded BLE attachment notification.
        .onReceive(deviceConnectionManager.$isPhoneAttached) { isAttached in
            handlePhoneAttachmentChange(isAttached)
        }
        .onAppear {
            if (startsInAttachedMode || startsInManualPreview) && !hasConsumedInitialAttachedMode {
                hasConsumedInitialAttachedMode = true
                if startsInManualPreview && eyeDisplayMode == .normal {
                    requestManualPreview()
                } else if eyeDisplayMode == .normal && deviceConnectionManager.isPhoneAttached == true {
                    enterEyes(mode: .sensorTriggered)
                }
            }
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
        .alert("이야기가 담긴 당근 기록을 준비하지 못했어요", isPresented: $showsOnboardingSnackError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(aSessionStoryID == nil
                 ? "이번 교감에서 저장된 이야기를 찾지 못했어요. 양파카에게 다시 이야기해 주세요."
                 : seedStore.storageError ?? "다시 시도해 주세요.")
        }
        .onReceive(deviceConnectionManager.nfcTags) { sequence, requestID in
            guard scenePhase == .active, deviceConnectionManager.state.isReady else { return }
            guard let seed = seedStore.reserveOldestSnack(requestID: requestID) else {
                nfcFeedingMessage = seedStore.storageError ?? (seedStore.seeds.contains(where: { $0.hardwareFeedID != nil })
                    ? "이전 NFC 먹이기의 확인이 필요해요. 당근은 예약 보관 중이에요."
                    : "먹일 수 있는 간식이 없어요.")
                return
            }
            nfcFeedingMessage = "당근을 예약했어요. 본체 응답을 기다려요."
            if !deviceConnectionManager.sendNFCFeeding(sequence: sequence, requestID: requestID, emotion: seed.emotion) {
                seedStore.finishHardwareFeeding(requestID: requestID, accepted: false)
                nfcFeedingMessage = seedStore.storageError ?? "본체에 먹이기를 요청하지 못했어요."
            }
        }
        .onReceive(deviceConnectionManager.nfcFeedingResults) { requestID, accepted in
            let emotion = seedStore.seeds.first(where: { $0.hardwareFeedID == requestID })?.emotion
            guard seedStore.finishHardwareFeeding(requestID: requestID, accepted: accepted) else {
                nfcFeedingMessage = seedStore.storageError
                return
            }
            nfcFeedingMessage = accepted ? "당근을 먹었어요." : "본체가 먹이기를 수락하지 않았어요. 당근은 보관돼 있어요."
            if accepted, let emotion { presentationController.presentCareEmotion(emotion, fromHardware: true) }
        }
        .overlay(alignment: .bottom) {
            if let message = nfcFeedingMessage ?? (seedStore.seeds.contains(where: { $0.hardwareFeedID != nil })
                ? "확인되지 않은 NFC 먹이기가 있어요. 당근은 예약 보관 중이에요." : nil) {
                VStack(spacing: 8) {
                    Text(message).font(.callout)
                    if seedStore.seeds.contains(where: { $0.hardwareFeedID != nil }), !deviceConnectionManager.isNFCFeedingPending {
                        Button("본체 동작 확인 후 기록 정리") { showsNFCRecovery = true }
                    }
                }
                .padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding().accessibilityIdentifier("nfc-feeding-status")
            }
        }
        .task(id: nfcFeedingMessage) {
            guard nfcFeedingMessage == "당근을 먹었어요." else { return }
            do {
                try await Task.sleep(for: .milliseconds(1500))
                try Task.checkCancellation()
                nfcFeedingMessage = nil
            } catch is CancellationError {
                // A newer status or a disappearing view cancels dismissal.
            } catch { }
        }
        .confirmationDialog("본체가 당근의 감정 동작을 실행했나요?", isPresented: $showsNFCRecovery, titleVisibility: .visible) {
            Button("실행했어요 · 당근 사용 확정") { resolveNFCReservation(accepted: true) }
            Button("실행하지 않았어요 · 당근 반환") { resolveNFCReservation(accepted: false) }
            Button("취소", role: .cancel) { }
        } message: {
            Text("연결이 끊겨 결과를 확인하지 못했어요. 본체의 실제 동작을 확인하고 선택해 주세요.")
        }
        // Keyboard presentation must not change the mode by shrinking the content height.
        .ignoresSafeArea(.keyboard)
        .sheet(item: $observationDraft) { draft in
            NavigationStack {
                YangpacaObservationTestView(attachedSession: draft)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("닫기") { observationDraft = nil }
                        }
                    }
            }
        }
    }

    private func resolveNFCReservation(accepted: Bool) {
        guard !deviceConnectionManager.isNFCFeedingPending,
              let id = seedStore.seeds.compactMap(\.hardwareFeedID).first else { return }
        if seedStore.finishHardwareFeeding(requestID: id, accepted: accepted) {
            nfcFeedingMessage = accepted ? "당근 사용을 기록했어요." : "당근을 창고에 돌려놓았어요."
        } else { nfcFeedingMessage = seedStore.storageError }
    }

    private var attachedMode: some View {
        EmotionControlView(onObservationTranscript: { [sessionID = observationSessionID] text, isFinal, id in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.record(text, isFinal: isFinal, utteranceID: id)
        }, onObservationEvent: { [sessionID = observationSessionID] event in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.recordEvent(event)
        }, onObservationDizzy: { [sessionID = observationSessionID] event in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.recordDizzy(event)
        })
            .overlay(alignment: .topTrailing) {
                if eyeDisplayMode == .manualPreview {
                    Button("이야기 마치고 일지 보기", systemImage: "book.closed") {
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
                    Button("이야기 마치고 일지 보기", systemImage: "book.closed") {
                        finishInteractionSession()
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(Colors.Orange.main)
                    .padding(12)
                    .accessibilityIdentifier("debug-return-to-portrait")
                }
            }
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
    }

    private func handlePhoneAttachmentChange(_ isAttached: Bool?) {
        guard let isAttached, !showsPostInteractionStory, !showsMemoryPrompt,
              !showsStoneReward, recalledSnack == nil, !showsAttachmentGuide,
              observationDraft == nil else { return }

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
        InterfaceOrientationCoordinator.shared.lockPortrait()
    }

    private func finishAttachmentGuide() {
        guard showsAttachmentGuide, eyeDisplayMode == .normal else { return }
        // The guide completes only on ATTACHED. Use that event directly because
        // @Published delivers it before the manager's stored value is updated.
        showsAttachmentGuide = false
        enterEyes(mode: .sensorTriggered)
    }

    // Settings and attachment guides keep a hardware-independent development route.
    private func requestManualPreview() {
        guard eyeDisplayMode == .normal else { return }
        showsAttachmentGuide = false
        enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
    }

    private func enterEyes(mode: EyeDisplayMode) {
        guard mode.showsEyes else { return }
        observationTranscript = AttachedObservationTranscript()
        observationSessionID = UUID()
        sessionSnapshot = InteractionSessionSnapshot(seeds: seedStore.seeds)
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

        // Consume the snapshot before presenting the memory so duplicate
        // DETACHED notifications cannot finish the same session twice.
        sessionSnapshot = nil
        observationDraft = observationTranscript.draft()
        eyeDisplayMode = .normal
        if selectedUTMode == .b && !hasCompletedUT {
            let earned = snapshot.summary(current: seedStore.seeds).earned.filter { $0.consumedAt == nil }
            if let story = earned.last(where: { $0.source == .story }) {
                sessionMemorySnack = seedStore.prepareMemoryCarrot(from: story) ?? story
            } else {
                sessionMemorySnack = earned.last(where: { $0.snack == .carrot }) ?? earned.last
            }
            showsStoneReward = true
            requestPortraitOrientation()
            return
        }
        if !hasShownPostInteractionStory && !hasCompletedUT {
            let summary = snapshot.summary(current: seedStore.seeds)
            aSessionStoryID = summary.earned.last(where: { $0.source == .story })?.id
            aSessionEatenCarrotID = summary.eaten.last(where: { $0.snack == .carrot })?.id
            hasShownPostInteractionStory = true
            showsPostInteractionStory = true
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else {
            sessionMemorySnack = nil
            showsStoneReward = true
            requestPortraitOrientation()
        }
    }

    private func applyCurrentOrientation() {
        if showsPostInteractionStory {
            InterfaceOrientationCoordinator.shared.lockPortrait()
        } else if eyeDisplayMode.showsEyes {
            requestLandscapeOrientation()
        } else {
            InterfaceOrientationCoordinator.shared.lockPortrait()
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
        InterfaceOrientationCoordinator.shared.lockPortrait(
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
