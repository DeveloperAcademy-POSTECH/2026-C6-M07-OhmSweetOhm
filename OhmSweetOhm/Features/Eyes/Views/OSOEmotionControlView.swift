import AVFoundation
import SwiftUI

struct OSOEmotionControlView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController
    @EnvironmentObject private var interactionService: OSOInteractionService
    @State private var showsAIDiagnostics = false
    @State private var showsDevicePicker = false
#if DEBUG
    @State private var lastCarrotAt: Date?
    @State private var carrotReadCount = 0
    @State private var showsCarrotNotice = false
#endif
    @StateObject private var handTrackingController = OSOHandTrackingController()
    @StateObject private var greetingInteractionController = OSOGreetingInteractionController()
    @StateObject private var deviceMotionController = OSODeviceMotionController()
    @StateObject private var emotionSoundPlayer = OSOEmotionSoundPlayer()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            OSOAnimatedEyesView(
                presentationController: presentationController,
                gazeOffset: handTrackingController.gazeOffset
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("표시 중: \(presentationController.displayedEmotion.title)")
                            .accessibilityIdentifier("production-emotion-status")

#if DEBUG
                        if let lastCarrotAt {
                            Text("🥕 당근 NFC 수신 \(carrotReadCount)회 · \(lastCarrotAt.formatted(.dateTime.hour().minute().second()))")
                                .foregroundStyle(.green)
                                .accessibilityIdentifier("debug-nfc-carrot-status")
                        } else {
                            Text("NFC 당근 수신 대기")
                                .accessibilityIdentifier("debug-nfc-carrot-status")
                        }
                        if handTrackingController.cameraMessage == nil {
                            Text(handTrackingController.trackingStatus)
                                .accessibilityIdentifier("production-hand-tracking-status")
                        }
                        Text(greetingInteractionController.status)
                            .accessibilityIdentifier("production-greeting-detection-status")
                        Text(greetingInteractionController.fistStatus)
                            .accessibilityIdentifier("production-fist-detection-status")
                        Text(deviceMotionController.status)
                            .accessibilityIdentifier("production-motion-status")
                        OSOEmotionIntelligenceStatus(intelligence: greetingInteractionController.intelligence)
#endif

                        if let message = handTrackingController.cameraMessage {
                            Text(message)
                                .accessibilityIdentifier("production-hand-tracking-message")
                        }
                        OSOGreetingListeningStatus(speech: greetingInteractionController.speech)
                        if handTrackingController.cameraMessage != nil || greetingInteractionController.speech.message != nil {
                            OSOOpenSettingsButton()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))

                    Spacer()
                }

                Spacer(minLength: 0)

                controls
            }
            .safeAreaPadding(12)
        }
#if DEBUG
        .overlay(alignment: .topTrailing) {
            if showsCarrotNotice {
                Label("당근 NFC를 읽었어요 · \(carrotReadCount)회", systemImage: "checkmark.circle.fill")
                    .font(.callout.bold())
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.green.opacity(0.9), in: Capsule())
                    .padding(12)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("debug-nfc-carrot-notice")
            }
        }
        .onReceive(deviceConnectionManager.carrotEvents) { _ in
            guard scenePhase == .active, deviceConnectionManager.state.isReady else { return }
            carrotReadCount += 1
            lastCarrotAt = .now
            showsCarrotNotice = true
        }
        .task(id: lastCarrotAt) {
            guard lastCarrotAt != nil else { return }
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            showsCarrotNotice = false
        }
#endif
        .sheet(isPresented: $showsAIDiagnostics) {
            OSOEmotionDiagnosticsView(intelligence: greetingInteractionController.intelligence)
        }
        .sheet(isPresented: $showsDevicePicker) {
            NavigationStack {
                OSOConnectionView(manager: deviceConnectionManager)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showsDevicePicker = false }
                        }
                    }
            }
        }
        .persistentSystemOverlays(.hidden)
        .accessibilityIdentifier("production-eye-landscape-screen")
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            prepareLandscapeAudio()
            presentationController.presentEmotion(.greeting)
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
            guard scenePhase == .active else { return }
            do { try OSOLandscapeAudioSession.protectSpeakerOutput() }
            catch {
#if DEBUG
                print("스피커 출력 경로 복구 실패: \(error)")
#endif
            }
        }
        .task(id: scenePhase) {
            let greeting = greetingInteractionController
            if scenePhase == .active {
                presentationController.start(reducesMotion: reducesMotion)
                await handTrackingController.start(
                    onHandSample: { [weak greeting] point, time in
                        greeting?.receiveHand(point, at: time)
                    },
                    onFistSample: { [weak greeting] hand, time in
                        greeting?.receiveFist(hand, at: time)
                    },
                    onTrackingReset: { [weak greeting] in
                        greeting?.resetHand()
                    }
                )
                guard !Task.isCancelled else { return }
                await greeting.start(
                    onGreeting: { presentationController.presentImmediateEmotion(.greeting) },
                    onAngry: { presentationController.presentImmediateEmotion(.angry) },
                    onEmotion: { presentationController.presentEmotion($0) },
                    onAcknowledgement: { presentationController.acknowledgeEmotion($0) },
                    onVoiceActivity: {
                        presentationController.setSpeechActive($0)
                        interactionService.setSpeechActive($0)
                    },
                    currentEmotion: presentationController.displayedEmotion
                )
                guard !Task.isCancelled, scenePhase == .active else { return }
                deviceMotionController.start { time in
                    greeting.receiveDeviceShake(at: time)
                    presentationController.presentImmediateEmotion(.dizzy)
                }
            } else {
                interactionService.stop()
                deviceMotionController.stop()
                greeting.stop()
                emotionSoundPlayer.stop()
                handTrackingController.stop()
                presentationController.stop()
            }
        }
        .onDisappear {
            interactionService.stop()
            deviceMotionController.stop()
            greetingInteractionController.stop()
            emotionSoundPlayer.stop()
            handTrackingController.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: handTrackingController.gazePhase) { _, phase in
            presentationController.updateGazePhase(phase)
        }
        .onChange(of: presentationController.displayedEmotion) { _, emotion in
            greetingInteractionController.intelligence.updateDisplayedEmotion(emotion)
        }
        .background {
            OSOConversationAttentionBridge(intelligence: greetingInteractionController.intelligence,
                                           presentation: presentationController)
        }
        .onChange(of: presentationController.soundCueID) { _, _ in
            guard scenePhase == .active else { return }
            emotionSoundPlayer.play(presentationController.displayedEmotion, eating: presentationController.usesEatingSound) { vocalizing in
                greetingInteractionController.speech.setPetVocalizing(vocalizing)
            }
        }
    }

    private func prepareLandscapeAudio() {
        do { try OSOLandscapeAudioSession.prepare() }
        catch {
#if DEBUG
            print("가로 모드 오디오 준비 실패: \(error)")
#endif
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(OSOEmotion.displayOrder, id: \.rawValue) { emotion in
                        Button(emotion.title) {
                            greetingInteractionController.intelligence.protectImmediateEmotion(
                                emotion, at: ProcessInfo.processInfo.systemUptime
                            )
                            presentationController.presentImmediateEmotion(emotion)
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(
                            presentationController.displayedEmotion == emotion
                                ? .orange
                                : .gray.opacity(0.78)
                        )
                        .accessibilityIdentifier("production-emotion-\(emotion.rawValue)")
                    }
                }
            }

            Button("AI 진단") { showsAIDiagnostics = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityIdentifier("production-ai-diagnostics")

            Button("중앙 맞추기", action: handTrackingController.calibrateNeutralCenter)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .disabled(!handTrackingController.canCalibrate)
                .accessibilityHint("손을 두 눈의 가운데 앞에 놓은 뒤 눌러 시선 중앙을 맞춥니다")
                .accessibilityIdentifier("production-gaze-calibrate")

            Button { showsDevicePicker = true } label: {
                Image(
                    systemName: deviceConnectionManager.state.isReady
                        ? "antenna.radiowaves.left.and.right.circle.fill"
                        : "antenna.radiowaves.left.and.right"
                )
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .tint(.white)
            .accessibilityLabel("ESP32 기기 선택 및 연결 관리")
            .accessibilityIdentifier("production-ble-connection")
        }
        .padding(8)
        .background(.black.opacity(0.62), in: Capsule())
    }
}

private struct OSOEmotionIntelligenceStatus: View {
    @ObservedObject var intelligence: OSOEmotionIntelligenceController

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(intelligence.status)
                .accessibilityIdentifier("production-ai-emotion-status")
            if !intelligence.heardUtterance.isEmpty {
                Text("AI 입력: \(intelligence.heardUtterance)")
                    .lineLimit(1)
                    .accessibilityIdentifier("production-ai-emotion-input")
            }
        }
    }
}

private struct OSOGreetingListeningStatus: View {
    @ObservedObject var speech: OSOGreetingSpeechController

    var body: some View {
        if let message = speech.message {
            Text(message)
                .accessibilityIdentifier("production-greeting-message")
        }
#if DEBUG
        if speech.message == nil, speech.isListening {
            Text("말을 듣는 중 · 손동작과 말에 맞춰 반응해요")
                .accessibilityIdentifier("production-greeting-listening")
        }
        if !speech.recognizedText.isEmpty {
            Text("들은 말: \(speech.recognizedText)")
                .lineLimit(1)
                .accessibilityIdentifier("production-greeting-transcript")
        }
#endif
    }
}

private extension OSOEmotion {
    var title: String {
        switch self {
        case .idle: "Idle"
        case .greeting: "Greeting"
        case .happy: "Happy"
        case .surprised: "Surprised"
        case .questioned: "Questioned"
        case .disappointed: "Disappointed"
        case .angry: "Angry"
        case .expectation: "Expectation"
        case .dizzy: "Dizzy"
        case .closedDownFast: "Closed Down Fast"
        case .closedDownSlow: "Closed Down Slow"
        case .closedUp: "Closed Up"
        }
    }
}

/// Observe the nested model directly; its published changes are not forwarded by
/// OSOGreetingInteractionController's ObservableObject publisher.
private struct OSOConversationAttentionBridge: View {
    @ObservedObject var intelligence: OSOEmotionIntelligenceController
    let presentation: OSOEmotionPresentationController

    var body: some View {
        Color.clear
            .onChange(of: intelligence.isAwaitingReaction, initial: true) { _, awaiting in
                presentation.setAwaitingReaction(awaiting)
            }
    }
}


private struct OSOEmotionDiagnosticsView: View {
    @ObservedObject var intelligence: OSOEmotionIntelligenceController
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("모델: \(intelligence.diagnosticModel)")
                            .font(.subheadline.monospaced())
                        Text(intelligence.status)
                            .font(.headline)
                            .accessibilityIdentifier("ai-diagnostics-current-status")
                        Text(intelligence.diagnosticBudget)
                        Text("DNS·연결·TLS·첫 응답 계측은 요청 종료 직후 추가됩니다. 연결 재사용 등으로 미측정일 수 있고, 연결 시간에는 TLS가 포함될 수 있습니다. 첫 응답 대기는 서버 처리와 네트워크 왕복을 포함합니다.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if intelligence.diagnosticTraces.isEmpty {
                            Text("눈 화면에서 말을 걸면 요청 기록이 표시됩니다.")
                                .foregroundStyle(.secondary)
                        }
                        if !intelligence.interactionEvents.isEmpty {
                            DisclosureGroup("듣기 → 실제 표정 타임라인") {
                                Text(intelligence.interactionEvents.joined(separator: "\n"))
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                        ForEach(intelligence.diagnosticTraces) { trace in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("#\(trace.id) · \(trace.input)")
                                        .font(.headline)
                                    Spacer()
                                    Text(trace.date, style: .time)
                                        .font(.caption)
                                }
                                Text(trace.outcome ?? trace.phase.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(trace.finishedAt == nil ? .orange : .primary)
                                Text(trace.summary(at: ProcessInfo.processInfo.systemUptime))
                                    .font(.caption.monospaced())
                                if let detail = trace.terminalTransportDescription {
                                    Text(detail)
                                        .font(.caption.monospaced())
                                }
                                ForEach(Array(trace.networkDetails.enumerated()), id: \.offset) { _, detail in
                                    Text(detail)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(Array(trace.events.enumerated()), id: \.offset) { _, event in
                                    Text(event)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        }
                        Text("최근 12건을 앱 메모리에만 보관합니다. 기록에는 API 키·음성 인식 원문·응답 본문이 포함되지 않습니다.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .textSelection(.enabled)
                }
            }
            .navigationTitle("AI 응답 진단")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(copied ? "복사됨" : "진단 복사") {
                        UIPasteboard.general.string = intelligence.diagnosticReport
                        copied = true
                    }
                    .accessibilityIdentifier("ai-diagnostics-copy")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
