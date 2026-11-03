// ContentView.swift
// 가로에서는 AttachedMode, 세로에서는 DetachedMode의 홈을 표시합니다.
// NFC UID를 확인하고 창고의 가장 오래된 당근을 예약한 뒤 저장된 감정을 전달합니다.
// 본체 수락 응답 이후 소비를 확정하며, 화면 표정은 본체에 재전송하지 않습니다.

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @State private var sessionSnapshot: InteractionSessionSnapshot?
    @State private var rewardSummary: InteractionRewardSummary?
    @State private var requestsRefrigerator = false
    @State private var forcesPortrait = false
    @State private var nfcFeedingMessage: String?
    @State private var showsNFCRecovery = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if geometry.size.width > geometry.size.height && !forcesPortrait && rewardSummary == nil {
                    attachedMode
                        .onAppear { sessionSnapshot = InteractionSessionSnapshot(seeds: seedStore.seeds) }
                } else {
                    HomeView(requestsRefrigerator: $requestsRefrigerator)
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
            .onChange(of: geometry.size.width > geometry.size.height) { _, landscape in
                if !landscape { forcesPortrait = false }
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
            // Temporary control for testing the attached-to-portrait reward flow.
            .overlay(alignment: .topTrailing) {
                Button("세로모드로 돌리기", systemImage: "rotate.left") {
                    let snapshot = sessionSnapshot ?? InteractionSessionSnapshot(seeds: seedStore.seeds)
                    rewardSummary = snapshot.summary(current: seedStore.seeds)
                    forcesPortrait = true
                    InterfaceOrientationCoordinator.shared.enableRotation(preferredOrientation: .portrait)
                }
                .font(.caption.bold())
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .padding(12)
                .accessibilityIdentifier("debug-return-to-portrait")
            }
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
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
