// ContentView.swift
// 아이폰 부착 상태 또는 사용자의 명시적인 요청에 따라 AttachedMode를 표시합니다.
// NFC UID를 확인하고 창고의 가장 오래된 당근을 예약한 뒤 저장된 감정을 전달합니다.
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
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @State private var sessionSnapshot: InteractionSessionSnapshot?
    @State private var rewardSummary: InteractionRewardSummary?
    @State private var requestsRefrigerator = false
    @State private var nfcFeedingMessage: String?
    @State private var showsNFCRecovery = false
    @State private var eyeDisplayMode = EyeDisplayMode.normal
    @State private var orientationErrorMessage: String?

    var body: some View {
        ZStack {
            if eyeDisplayMode.showsEyes {
                attachedMode
            } else {
                HomeView(
                    requestsRefrigerator: $requestsRefrigerator,
                    onShowEyes: enterManualPreview
                )
                .accessibilityHidden(rewardSummary != nil)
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
        .onReceive(deviceConnectionManager.nfcTags) { sequence, requestID in
            guard scenePhase == .active, deviceConnectionManager.state.isReady else { return }
            guard let seed = seedStore.reserveOldestCarrot(requestID: requestID) else {
                nfcFeedingMessage = seedStore.storageError ?? (seedStore.seeds.contains(where: { $0.hardwareFeedID != nil })
                    ? "이전 NFC 먹이기의 확인이 필요해요. 당근은 예약 보관 중이에요."
                    : "먹일 수 있는 당근이 없거나 가장 오래된 당근의 감정을 본체가 지원하지 않아요.")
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
        .confirmationDialog("본체가 당근의 감정 동작을 실행했나요?", isPresented: $showsNFCRecovery, titleVisibility: .visible) {
            Button("실행했어요 · 당근 사용 확정") { resolveNFCReservation(accepted: true) }
            Button("실행하지 않았어요 · 당근 반환") { resolveNFCReservation(accepted: false) }
            Button("취소", role: .cancel) { }
        } message: {
            Text("연결이 끊겨 결과를 확인하지 못했어요. 본체의 실제 동작을 확인하고 선택해 주세요.")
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

    private func resolveNFCReservation(accepted: Bool) {
        guard !deviceConnectionManager.isNFCFeedingPending,
              let id = seedStore.seeds.compactMap(\.hardwareFeedID).first else { return }
        if seedStore.finishHardwareFeeding(requestID: id, accepted: accepted) {
            nfcFeedingMessage = accepted ? "당근 사용을 기록했어요." : "당근을 창고에 돌려놓았어요."
        } else { nfcFeedingMessage = seedStore.storageError }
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
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
    }

    private func handlePhoneAttachmentChange(_ isAttached: Bool?) {
        guard let isAttached else { return }

        if isAttached {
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
        rewardSummary = snapshot.summary(current: seedStore.seeds)
        requestPortraitOrientation()
    }

    private func applyCurrentOrientation() {
        if eyeDisplayMode.showsEyes {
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
