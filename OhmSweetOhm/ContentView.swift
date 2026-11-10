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
    var startsInAttachedMode = false
    var startsInManualPreview = false
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.selectedUTModeKey) private var selectedUTMode = UTMode.a
    @AppStorage(AppPreferences.hasCompletedBInteractionGuideKey) private var hasCompletedBInteractionGuide = false
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @EnvironmentObject private var memoryStore: MemoryStore
    @EnvironmentObject private var diaryService: ObservationDiaryService
    @State private var activeWishID: String?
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

    var body: some View {
        ZStack {
            if eyeDisplayMode.showsEyes {
                attachedMode
            } else {
                HomeView(
                    onShowEyes: requestManualPreview,
                    onPreviewEyes: requestManualPreview,
                    onReset: onReset,
                    returnPresentationID: returnPresentationID
                )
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
            if !(eyeDisplayMode.showsEyes && isAttachedOnboardingSession),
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

    private func resolveNFCReservation(accepted: Bool) {
        guard !deviceConnectionManager.isNFCFeedingPending,
              let id = seedStore.seeds.compactMap(\.hardwareFeedID).first else { return }
        if seedStore.finishHardwareFeeding(requestID: id, accepted: accepted) {
            nfcFeedingMessage = accepted ? "당근 사용을 기록했어요." : "당근을 창고에 돌려놓았어요."
        } else { nfcFeedingMessage = seedStore.storageError }
    }

    private var attachedMode: some View {
        EmotionControlView(wishID: activeWishID, onWishCompleted: { completedWishID = $0 }, onObservationTranscript: { [sessionID = observationSessionID] text, isFinal, id in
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
            do { sessionPhotoFilename = try MemoryPhotoStorage.save(data) }
            catch { memoryStore.storageError = error.localizedDescription }
        }, onObservationDizzy: { [sessionID = observationSessionID] event in
            guard eyeDisplayMode.showsEyes, sessionID == observationSessionID else { return }
            observationTranscript.recordDizzy(event)
        }, onSpeechFinisher: { [sessionID = observationSessionID] finisher in
            guard sessionID == observationSessionID else { return }
            speechFinisher = finisher
        })
            .overlay(alignment: .center) {
                if isFinishingInteraction {
                    ProgressView("마지막 이야기를 정리하고 있어요…")
                        .padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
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
                    .disabled(isFinishingInteraction)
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
                    .disabled(isFinishingInteraction)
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
        guard let isAttached, !isFinishingInteraction else { return }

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

    // A manual request enters immediately; sensor-driven transitions still apply.
    private func requestManualPreview() {
        guard eyeDisplayMode == .normal else { return }
        enterEyes(mode: deviceConnectionManager.isPhoneAttached == true ? .sensorTriggered : .manualPreview)
    }

    private func enterEyes(mode: EyeDisplayMode) {
        guard mode.showsEyes else { return }
        let requestedWishID = UserDefaults.standard.string(forKey: AppPreferences.pendingWishIDKey)
        activeWishID = AttachedWishProgress(wishID: requestedWishID)?.kind.rawValue
        UserDefaults.standard.removeObject(forKey: AppPreferences.pendingWishIDKey)
        completedWishID = nil
        isAttachedOnboardingSession = activeWishID == nil && (selectedUTMode == .b ? !hasCompletedBInteractionGuide : !hasCompletedUT)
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

    private func exitManualPreview() {
        guard eyeDisplayMode == .manualPreview else { return }

        if deviceConnectionManager.isPhoneAttached == true {
            eyeDisplayMode = .sensorTriggered
        } else {
            finishInteractionSession()
        }
    }

    private func finishInteractionSession() {
        guard eyeDisplayMode.showsEyes, hasActiveInteractionSession, !isFinishingInteraction else { return }
        isFinishingInteraction = true
        let captureID = observationSessionID
        let finish = speechFinisher
        Task { @MainActor in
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
            returnPresentationID = UUID()
            eyeDisplayMode = .normal
            hasCompletedUT = true
            requestPortraitOrientation()
            isFinishingInteraction = false
        }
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
        .environmentObject(CharacterAssetStore())
        .environmentObject(MemoryStore())
        .environmentObject(ObservationDiaryService())
}
