// ContentView.swift
// 아이폰 부착 상태 또는 사용자의 명시적인 요청에 따라 AttachedMode를 표시합니다.
// NFC UID를 확인하고 창고의 가장 오래된 간식을 예약한 뒤 저장된 감정을 전달합니다.
// 본체 수락 응답 이후 소비를 확정하며, 화면 표정은 본체에 재전송하지 않습니다.

import Combine
import SwiftUI

struct ContentView: View {
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    var startsInAttachedMode = false
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var watchRemote: WatchRemoteReceiver
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @EnvironmentObject private var memoryStore: MemoryStore
    @EnvironmentObject private var diaryService: ObservationDiaryService
    @AppStorage(AppPreferences.interactionModeKey) private var interactionModeEnabled = false
    @State private var runsStep1 = false
    @State private var step1ReadyToReturn = false
    @State private var isStep1Return = false
    @State private var activeWishID: String?
    @State private var playsWishlistPerformance = false
    @State private var completedWishID: String?
    @State private var isAttachedOnboardingSession = false
    @State private var nfcFeedingMessage: String?
    @State private var showsNFCRecovery = false
    @State private var hasActiveInteractionSession = false
    @State private var isFinishingInteraction = false
    @State private var speechFinisher: GreetingSpeechController.DiaryFinisher?
    @State private var observationTranscript = AttachedObservationTranscript()
    @State private var sessionPhotoFilename: String?
    @State private var observationSessionID = UUID()
    @State private var returnPresentationID: UUID?
    @State private var eyeDisplayMode = EyeDisplayMode.normal
    @State private var orientationErrorMessage: String?
    @State private var hasConsumedInitialAttachedMode = false
    @State private var waitsForPhoneDetachment = false

    private var allowsNormalInteraction: Bool {
        eyeDisplayMode != .watchControl && !isAttachedOnboardingSession && (eyeDisplayMode == .interaction || (runsStep1 ? step1ReadyToReturn : hasCompletedUT))
    }

    var body: some View {
        ZStack {
            if eyeDisplayMode == .watchControl {
                WatchControlledEyesView(onExit: leaveWatchControl)
            } else if eyeDisplayMode.showsEyes {
                attachedMode
            } else {
                HomeView(
                    onShowWishlistEyes: requestWishlistPreview,
                    onShowEyes: requestManualPreview,
                    onStartFreeInteraction: requestFreeInteraction,
                    onStartWatchControl: requestWatchControl,
                    onStartStep1: requestStep1,
                    onReset: onReset,
                    onShowOnboarding: onShowOnboarding,
                    isStep1Return: isStep1Return,
                    returnPresentationID: returnPresentationID,
                    completedWishID: completedWishID
                )
            }
        }
        .onChange(of: interactionModeEnabled) { _, enabled in
            watchRemote.publishInteractionMode()
            Task { await applyWatchMode(enabled) }
        }
        // @Published immediately sends the manager's current value when this
        // view appears, then every decoded BLE attachment notification.
        .onReceive(deviceConnectionManager.$isPhoneAttached) { isAttached in
            handlePhoneAttachmentChange(isAttached)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            guard runsStep1, step1ReadyToReturn, scenePhase == .active,
                  UIDevice.current.orientation == .portrait else { return }
            leaveEyesManually()
        }
        .onAppear {
            watchPhotoStoreSetup()
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            if startsInAttachedMode && !hasConsumedInitialAttachedMode {
                hasConsumedInitialAttachedMode = true
                if eyeDisplayMode == .normal {
                    enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
                }
            }
            applyCurrentOrientation()
            #if PHOTO_QR_AUTO_UPLOAD
            Task { await PhotoQRUploadService.shared.resume() }
            #endif
        }
        .onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                applyCurrentOrientation()
                #if PHOTO_QR_AUTO_UPLOAD
                Task { await PhotoQRUploadService.shared.resume() }
                #endif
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
        .onReceive(deviceConnectionManager.nfcTags) { sequence, requestID in
            // Tutorial tags advance the guide in EmotionControlView only. They
            // must never reserve inventory or leave feeding status on later screens.
            guard allowsNormalInteraction else {
                nfcFeedingMessage = nil
                return
            }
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
            if eyeDisplayMode != .watchControl, accepted, let emotion {
                presentationController.presentCareEmotion(emotion, fromHardware: true)
            }
        }
        .overlay(alignment: .bottom) {
            if allowsNormalInteraction,
               let message = nfcFeedingMessage ?? (seedStore.seeds.contains(where: { $0.hardwareFeedID != nil })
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
    }

    private func watchPhotoStoreSetup() {
        watchRemote.photoStore = memoryStore
        watchRemote.onInteractionModeRequested = { enabled in
            await applyWatchMode(enabled)
        }
    }

    @MainActor
    @discardableResult
    private func applyWatchMode(_ enabled: Bool) async -> Bool {
        guard let destination = eyeDisplayMode.watchDestination(interactionEnabled: enabled),
              !isFinishingInteraction else { return false }
        guard eyeDisplayMode != destination else { return true }
        if hasActiveInteractionSession {
            await closeInteractionSession(returnMode: .watchControl)
        }
        // Stop the outgoing screen's sequence before the incoming screen claims
        // the shared presenter; ownership protection intentionally skips late teardown.
        presentationController.onEmotionVoiceRequested = nil
        presentationController.stop(reason: "watch_mode_transition")
        if deviceConnectionManager.state.isReady && !deviceConnectionManager.isLegacyNFCConnection {
            deviceConnectionManager.sendEmotion(.idle)
        }
        if destination == .interaction {
            runsStep1 = false
            waitsForPhoneDetachment = false
            enterEyes(mode: .interaction)
        } else {
            nfcFeedingMessage = nil
            activeWishID = nil
            runsStep1 = false
            isAttachedOnboardingSession = false
            eyeDisplayMode = .watchControl
            requestLandscapeOrientation()
        }
        return eyeDisplayMode == destination
    }

    private func resolveNFCReservation(accepted: Bool) {
        guard !deviceConnectionManager.isNFCFeedingPending,
              let id = seedStore.seeds.compactMap(\.hardwareFeedID).first else { return }
        if seedStore.finishHardwareFeeding(requestID: id, accepted: accepted) {
            nfcFeedingMessage = accepted ? "당근 사용을 기록했어요." : "당근을 창고에 돌려놓았어요."
        } else { nfcFeedingMessage = seedStore.storageError }
    }

    private var attachedMode: some View {
        EmotionControlView(runsStep1: runsStep1, skipsInteractionGuide: eyeDisplayMode == .interaction, wishID: activeWishID, playsWishlistPerformance: playsWishlistPerformance, onStep1Ready: { step1ReadyToReturn = true }, onExit: leaveEyesManually, onWishCompleted: { completedWishID = $0 }, onObservationTranscript: { [sessionID = observationSessionID] text, isFinal, id in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.record(text, isFinal: isFinal, utteranceID: id)
            if isFinal {
                DiaryFlowAudit.record("transcript_received", session: sessionID.uuidString,
                    fields: ["utterance": String(id), "characters": String(text.count), "final": "true"])
            }
        }, onObservationEvent: { [sessionID = observationSessionID] event in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.recordEvent(event)
            DiaryFlowAudit.record("interaction_received", session: sessionID.uuidString,
                fields: ["source": event.source.rawValue, "eventID": event.eventID])
        }, onMemoryPhoto: { [sessionID = observationSessionID] data in
            guard eyeDisplayMode.showsEyes, hasActiveInteractionSession, !isFinishingInteraction,
                  sessionID == observationSessionID, sessionPhotoFilename == nil else { return }
            do {
                sessionPhotoFilename = try MemoryPhotoStorage.save(data)
                #if PHOTO_QR_AUTO_UPLOAD
                PhotoQRUploadService.shared.enqueueCapturedPhoto(data, captureID: sessionID)
                #endif
            }
            catch { memoryStore.storageError = error.localizedDescription }
        }, onObservationDizzy: { [sessionID = observationSessionID] event in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.recordDizzy(event)
        }, onSpeechFinisher: { [sessionID = observationSessionID] finisher in
            guard sessionID == observationSessionID else { return }
            speechFinisher = finisher
        })
            .id(observationSessionID)
            .overlay(alignment: .center) {
                if isFinishingInteraction {
                    ProgressView("마지막 이야기를 정리하고 있어요…")
                        .padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
    }

    private func handlePhoneAttachmentChange(_ isAttached: Bool?) {
        guard eyeDisplayMode != .watchControl, eyeDisplayMode != .interaction else { return }
        guard let isAttached else { return }
        if waitsForPhoneDetachment {
            if !isAttached { waitsForPhoneDetachment = false }
            return
        }
        guard !isFinishingInteraction else { return }

        if isAttached {
            if eyeDisplayMode == .manualPreview {
                eyeDisplayMode = .sensorTriggered
                return
            }
            guard eyeDisplayMode == .normal else { return }
            if !interactionModeEnabled { requestWatchControl(); return }
            enterEyes(mode: .sensorTriggered)
        } else if eyeDisplayMode == .sensorTriggered {
            finishInteractionSession()
        }
    }

    private func requestFreeInteraction() {
        guard eyeDisplayMode == .normal else { return }
        interactionModeEnabled = true
        runsStep1 = false
        waitsForPhoneDetachment = false
        enterEyes(mode: .interaction)
    }

    private func requestWatchControl() {
        guard eyeDisplayMode == .normal else { return }
        interactionModeEnabled = false
        nfcFeedingMessage = nil
        eyeDisplayMode = .watchControl
        requestLandscapeOrientation()
    }

    private func leaveWatchControl() {
        waitsForPhoneDetachment = deviceConnectionManager.isPhoneAttached == true
        eyeDisplayMode = .normal
        requestPortraitOrientation()
    }

    private func leaveEyesManually() {
        waitsForPhoneDetachment = deviceConnectionManager.isPhoneAttached == true
        finishInteractionSession()
    }

    /// Wishlist entry always carries its selected wish, independent of onboarding completion.
    private func requestWishlistPreview(_ wishID: String) {
        guard eyeDisplayMode == .normal,
              AttachedWishProgress(wishID: wishID) != nil else { return }
        UserDefaults.standard.set(wishID, forKey: AppPreferences.pendingWishIDKey)
        requestManualPreview()
    }

    // A manual request enters immediately; sensor-driven transitions still apply.
    private func requestStep1() {
        guard eyeDisplayMode == .normal else { return }
        // 시연용 Step1 시작 시 첫 위시리스트의 세 항목을 완료로 표시합니다.
        UserDefaults.standard.set(3, forKey: AppPreferences.greetingWishStepsKey)
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishIDKey)
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishPerformanceKey)
        step1ReadyToReturn = false
        isStep1Return = false
        runsStep1 = true
        waitsForPhoneDetachment = false
        enterEyes(mode: .manualPreview)
    }

    private func requestManualPreview() {
        guard eyeDisplayMode == .normal else { return }
        if UserDefaults.standard.string(forKey: AppPreferences.pendingWishIDKey) == nil {
            requestWatchControl()
            return
        }
        runsStep1 = false
        waitsForPhoneDetachment = false
        enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
    }

    private func enterEyes(mode: EyeDisplayMode) {
        guard mode.showsEyes else { return }
        let requestedWishID = mode == .interaction ? nil : UserDefaults.standard.string(forKey: AppPreferences.pendingWishIDKey)
        activeWishID = AttachedWishProgress(wishID: requestedWishID)?.kind.rawValue
        playsWishlistPerformance = UserDefaults.standard.bool(forKey: AppPreferences.pendingWishPerformanceKey)
            && activeWishID == "greeting"
            && UserDefaults.standard.integer(forKey: AppPreferences.greetingWishStepsKey) >= 3
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishIDKey)
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishPerformanceKey)
        completedWishID = nil
        isAttachedOnboardingSession = mode != .interaction && !runsStep1 && activeWishID == nil && !hasCompletedUT
        if isAttachedOnboardingSession {
            nfcFeedingMessage = nil
            showsNFCRecovery = false
        }
        speechFinisher = nil
        observationTranscript = AttachedObservationTranscript()
        observationSessionID = UUID()
        if let filename = sessionPhotoFilename { MemoryPhotoStorage.remove(filename) }
        sessionPhotoFilename = nil
        hasActiveInteractionSession = true
        DiaryFlowAudit.record("attached_session_started", session: observationSessionID.uuidString,
            fields: ["mode": String(describing: mode)])
        eyeDisplayMode = mode
        requestLandscapeOrientation()
    }

    private func finishInteractionSession(returnMode: EyeDisplayMode = .normal) {
        Task { await closeInteractionSession(returnMode: returnMode) }
    }

    @MainActor
    private func closeInteractionSession(returnMode: EyeDisplayMode) async {
        guard eyeDisplayMode.showsEyes, hasActiveInteractionSession, !isFinishingInteraction else { return }
        isFinishingInteraction = true
        let captureID = observationSessionID
        let finish = speechFinisher
        await finish?()
        guard captureID == observationSessionID, hasActiveInteractionSession else {
            isFinishingInteraction = false
            return
        }
        // Finish once even if the device repeats DETACHED; retain all captured
        // speech and interactions independently of the removed feeding screens.
        hasActiveInteractionSession = false
        let draft = observationTranscript.draft()
        DiaryFlowAudit.record("attached_session_closed", session: draft.id.uuidString,
            fields: ["captureSession": observationSessionID.uuidString, "utterances": String(draft.utterances.count),
                "finalTurns": String(draft.utterances.filter(\.isFinal).count), "characters": String(draft.text.count),
                "unfinished": String(draft.hasUnfinishedSpeech), "events": String(draft.events.count)])
        let saved = memoryStore.recordSession(draft, photoFilename: sessionPhotoFilename,
            completedWishID: completedWishID, isOnboardingSession: isAttachedOnboardingSession)
        if !saved, let filename = sessionPhotoFilename { MemoryPhotoStorage.remove(filename) }
        sessionPhotoFilename = nil
        DiaryFlowAudit.record("session_snapshot_saved", session: draft.id.uuidString, fields: ["success": String(saved)])
        if saved && !isAttachedOnboardingSession && (!draft.text.isEmpty || draft.hasInteractions) {
            diaryService.generate(draft, store: memoryStore)
        }
        isStep1Return = runsStep1 && saved
        returnPresentationID = UUID()
        eyeDisplayMode = returnMode
        hasCompletedUT = true
        isAttachedOnboardingSession = false
        runsStep1 = false
        step1ReadyToReturn = false
        if returnMode.showsEyes { requestLandscapeOrientation() }
        else { requestPortraitOrientation() }
        isFinishingInteraction = false
    }

    private func applyCurrentOrientation() {
        if eyeDisplayMode.showsEyes { requestLandscapeOrientation() }
        else { InterfaceOrientationCoordinator.shared.lockPortrait() }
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
        .environmentObject(MemoryStore())
        .environmentObject(ObservationDiaryService())
}
