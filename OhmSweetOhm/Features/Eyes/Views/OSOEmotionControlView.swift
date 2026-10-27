import AVFoundation
import SwiftUI

struct OSOEmotionControlView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController
    @EnvironmentObject private var interactionService: OSOInteractionService
    @State private var showsAIDiagnostics = false
    @State private var showsTranscript = false
    @State private var showsSoundSettings = false
    @State private var showsDevicePicker = false
    @State private var lifecycleScreenID = UUID()

    private func traceLifecycle(_ event: String) {
        OSOLatencyAudit.record("eye_view_\(event)_screen_\(lifecycleScreenID.uuidString.prefix(8))_phase_\(String(describing: scenePhase))_appState_\(UIApplication.shared.applicationState.rawValue)_cancelled_\(Task.isCancelled)")
    }
#if DEBUG
    @State private var lastCarrotAt: Date?
    @State private var carrotReadCount = 0
    @State private var showsCarrotNotice = false
#endif
    @StateObject private var personTrackingController = OSOPersonTrackingController()
    @StateObject private var greetingInteractionController = OSOGreetingInteractionController()
    @StateObject private var deviceMotionController = OSODeviceMotionController()
    @StateObject private var emotionSoundPlayer = OSOEmotionSoundPlayer()
    @StateObject private var listeningSoundPlayer = OSOListeningSoundPlayer()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            OSOAnimatedEyesView(
                presentationController: presentationController,
                gazeOffset: personTrackingController.gazeOffset,
                tracksPerson: personTrackingController.gazePhase != .searching
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("표시 중: \(visibleEmotion.title)")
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
                        if personTrackingController.cameraMessage == nil {
                            Text(personTrackingController.trackingStatus)
                                .accessibilityIdentifier("production-person-tracking-status")
                        }
                        Text(greetingInteractionController.status)
                            .accessibilityIdentifier("production-greeting-detection-status")
                        Text(greetingInteractionController.fistStatus)
                            .accessibilityIdentifier("production-fist-detection-status")
                        Text(deviceMotionController.status)
                            .accessibilityIdentifier("production-motion-status")
                        OSOEmotionIntelligenceStatus(intelligence: greetingInteractionController.intelligence)
#endif

                        if let message = personTrackingController.cameraMessage {
                            Text(message)
                                .accessibilityIdentifier("production-hand-tracking-message")
                        }
                        OSOGreetingListeningStatus(speech: greetingInteractionController.speech)
                        if personTrackingController.cameraMessage != nil || greetingInteractionController.speech.message != nil {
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
            OSOEmotionDiagnosticsView(intelligence: greetingInteractionController.intelligence,
                                      presentation: presentationController)
        }
        .sheet(isPresented: $showsTranscript) {
            OSOSpeechTranscriptView(
                speech: greetingInteractionController.speech,
                intelligence: greetingInteractionController.intelligence,
                presentation: presentationController
            )
        }
        .sheet(isPresented: $showsSoundSettings) {
            OSOSoundLevelView(player: emotionSoundPlayer, listeningPlayer: listeningSoundPlayer,
                              presentation: presentationController) {
                greetingInteractionController.speech.setPetVocalizing($0)
            }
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
        .onAppear {
            traceLifecycle("appear")
            // The screen owns the shared presenter. A child renderer or sheet
            // must not stop it while speech callbacks remain active.
            if scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            do { try OSOLandscapeAudioSession.prepare() }
            catch {
#if DEBUG
                print("가로 화면 오디오 세션 준비 실패: \(error)")
#endif
            }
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
            traceLifecycle("phase_task_enter")
            defer { traceLifecycle("phase_task_exit") }
            let greeting = greetingInteractionController
            if scenePhase == .active {
                presentationController.start(reducesMotion: reducesMotion)
                await personTrackingController.start(
                    onFistSample: { [weak greeting] hand, time in
                        greeting?.receiveFist(hand, at: time)
                    },
                    onTrackingReset: { [weak greeting] in
                        greeting?.resetHand()
                    }
                )
                traceLifecycle("camera_start_returned")
                guard !Task.isCancelled else { return }
                await greeting.start(
                    onGreeting: { presentationController.presentImmediateEmotion(.greeting) },
                    onAngry: { presentationController.presentImmediateEmotion(.angry) },
                    onWink: {
                        guard scenePhase == .active else { return }
                        presentationController.start(reducesMotion: reducesMotion)
                        presentationController.presentWink()
                    },
                    onEmotion: { presentationController.presentEmotion($0) },
                    onAcknowledgement: { presentationController.acknowledgeEmotion($0) },
                    onVoiceActivity: { presentationController.setSpeechActive($0) },
                    onListeningTranscript: { presentationController.observeListeningTranscript($0, isFinal: $1) },
                    onListeningInvalidated: { presentationController.invalidateListeningTranscript() },
                    onListeningReaction: { presentationController.presentListeningReaction($0) },
                    currentEmotion: presentationController.displayedEmotion
                )
                traceLifecycle("speech_start_returned")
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
                listeningSoundPlayer.stop()
                personTrackingController.stop()
                presentationController.stop(reason: "scene_\(String(describing: scenePhase))_screen_\(lifecycleScreenID.uuidString.prefix(8))")
            }
        }
        .onDisappear {
            traceLifecycle("disappear")
            interactionService.stop()
            deviceMotionController.stop()
            greetingInteractionController.stop()
            emotionSoundPlayer.stop()
            listeningSoundPlayer.stop()
            personTrackingController.stop()
            presentationController.stop(reason: "view_disappear_screen_\(lifecycleScreenID.uuidString.prefix(8))")
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: personTrackingController.gazePhase) { _, phase in
            presentationController.updateGazePhase(phase)
        }
        .onChange(of: allowsAutonomousGaze, initial: true) { _, allowed in
            personTrackingController.allowsAutonomousMotion = allowed
        }
        .onChange(of: reducesMotion) { _, reduced in
            presentationController.setReducesMotion(reduced)
        }
        .onChange(of: showsSoundSettings) { _, visible in
            if !visible, scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .onChange(of: showsAIDiagnostics) { _, visible in
            if !visible, scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .onChange(of: showsTranscript) { _, visible in
            if !visible, scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .onChange(of: presentationController.speechIsActive) { _, active in
            if active { emotionSoundPlayer.stop() }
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
            listeningSoundPlayer.stop()
            emotionSoundPlayer.play(presentationController.displayedEmotion,
                                    speechIsActive: presentationController.speechIsActive) { vocalizing in
                greetingInteractionController.speech.setPetVocalizing(vocalizing)
            }
        }
        .onChange(of: presentationController.listeningSoundCueID) { _, _ in
            guard scenePhase == .active, !showsSoundSettings,
                  !presentationController.speechIsActive else { return }
            // This brief non-speech cue leaves the microphone and transcript live.
            listeningSoundPlayer.play()
        }
    }

    private var visibleEmotion: OSOEmotion {
        if presentationController.listeningReactionWeight > 0,
           let emotion = presentationController.listeningEmotion { return emotion }
        return presentationController.displayedEmotion
    }

    private var allowsAutonomousGaze: Bool {
        scenePhase == .active && !reducesMotion && !presentationController.isReacting
            && !presentationController.speechIsActive && !presentationController.awaitingReaction
            && presentationController.listeningReactionWeight == 0
            && presentationController.displayedEmotion == .idle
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

            Button("전사문", systemImage: "text.bubble") { showsTranscript = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityHint("음성 인식 원문과 감정 판단에 사용하는 최근 발화를 확인합니다")
                .accessibilityIdentifier("production-speech-transcript")

            Button("소리 설정", systemImage: "speaker.wave.2") { showsSoundSettings = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityIdentifier("production-sound-settings")

            Button("AI 진단") { showsAIDiagnostics = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityIdentifier("production-ai-diagnostics")

            Button("중앙 맞추기", action: personTrackingController.calibrateNeutralCenter)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .disabled(!personTrackingController.canCalibrate)
                .accessibilityHint("얼굴을 화면 정면에 둔 뒤 눌러 시선 중앙을 맞춥니다")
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

private struct OSOSoundLevelView: View {
    @ObservedObject var player: OSOEmotionSoundPlayer
    @ObservedObject var listeningPlayer: OSOListeningSoundPlayer
    @ObservedObject var presentation: OSOEmotionPresentationController
    let onActivityChanged: @MainActor (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var emotion: OSOEmotion = .happy
    @State private var variant = 0
    @State private var measured = ""
    @State private var result = ""
    @State private var listeningMeasured = ""
    @State private var listeningResult = ""

    private var measuredValue: Double? {
        Double(measured.replacingOccurrences(of: ",", with: "."))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("경청 확인음 · 50cm에서 50~60dBA") {
                    Text("말이 잠깐 끊겼을 때 짧게 한 번 들려주는 확인음이에요. 현재 기기 볼륨을 고정하고 스피커에서 50cm 떨어진 소음계로 A가중 Fast 최대값(LAFmax)을 측정하세요.")
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text("기기 볼륨: \(Int(listeningPlayer.systemVolume * 100))% · \(listeningPlayer.outputRouteDescription)")
                        Text(listeningPlayer.calibrationStatus).font(.caption)
                    }
                    Button("경청 확인음 재생") {
                        player.stop()
                        listeningMeasured = ""
                        listeningResult = ""
                        listeningPlayer.play(isPreview: true)
                    }
                    .disabled(presentation.speechIsActive)
                    Text(listeningPlayer.status).font(.caption)
                    TextField("확인음 실측 dBA (예: 55)", text: $listeningMeasured)
                        .keyboardType(.decimalPad)
                    Button("확인음 측정값으로 보정") {
                        guard let value = Double(listeningMeasured.replacingOccurrences(of: ",", with: ".")) else { return }
                        listeningResult = listeningPlayer.calibrate(measuredDBA: value)
                        listeningMeasured = ""
                    }
                    .disabled(Double(listeningMeasured.replacingOccurrences(of: ",", with: ".")) == nil)
                    if !listeningResult.isEmpty { Text(listeningResult) }
                    Text("범위를 벗어나면 55dBA를 목표로 보정해요. 다시 재생해 확인하세요. 기기 볼륨이나 출력 장치가 바뀌면 다시 측정해야 해요.")
                        .font(.caption)
                }
                Section("목표: 50cm에서 60~65dBA") {
                    Text("이 화면은 소리를 측정하지 않아요. 별도 소음계를 스피커에서 50cm 떨어뜨려 놓고, 조용한 곳에서 각 소리의 A가중 Fast 최대값(LAFmax)을 확인하세요.")
                    Text("기기 볼륨과 스피커 방향을 고정하세요. 볼륨이나 출력 장치가 바뀌면 다시 보정해야 해요.")
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text("현재 기기 볼륨: \(Int(player.systemVolume * 100))%")
                        Text("출력: \(player.outputRouteDescription)")
                        Text(player.playbackLevels).font(.caption.monospaced())
                        Text(player.calibrationStatus(emotion, variant: variant))
                    }
                }
                Section("각 감정 · 두 가지 소리별 보정") {
                    Picker("감정", selection: $emotion) {
                        ForEach(OSOEmotion.displayOrder.filter { $0 != .idle }, id: \.rawValue) {
                            Text($0.title).tag($0)
                        }
                    }
                    Picker("소리", selection: $variant) {
                        Text("1번").tag(0)
                        Text("2번").tag(1)
                    }
                    Button("선택한 소리 재생") {
                        listeningPlayer.stop()
                        measured = ""
                        result = ""
                        player.preview(emotion, variant: variant, onActivityChanged: onActivityChanged)
                    }
                    .disabled(presentation.speechIsActive)
                    Text(player.levelStatus).font(.caption)
                    TextField("실측 dBA 입력 (예: 68.2)", text: $measured)
                        .keyboardType(.decimalPad)
                    Button("측정값으로 보정") {
                        guard let value = measuredValue else { return }
                        result = player.calibrate(emotion, variant: variant, measuredDBA: value)
                        measured = ""
                    }
                    .disabled(measuredValue == nil)
                    if !result.isEmpty { Text(result) }
                    Text("범위를 벗어나면 62.5dBA를 목표로 보정해요. 보정 후에는 다시 재생·측정해 확인하세요. 앱 피크 제한을 해제한 상태로, 큰 출력에서는 음질이 깨질 수 있어요.")
                        .font(.caption)
                }
            }
            .navigationTitle("소리 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            .onChange(of: emotion) { _, _ in measured = ""; result = "" }
            .onChange(of: variant) { _, _ in measured = ""; result = "" }
            .onDisappear { player.stop(); listeningPlayer.stop() }
        }
    }
}

private struct OSOSpeechTranscriptView: View {
    @ObservedObject var speech: OSOGreetingSpeechController
    @ObservedObject var intelligence: OSOEmotionIntelligenceController
    @ObservedObject var presentation: OSOEmotionPresentationController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label(
                        speech.isListening ? "음성 인식 중" : "음성 인식 대기 중",
                        systemImage: speech.isListening ? "mic.fill" : "mic.slash"
                    )
                    .font(.headline)
                    .accessibilityIdentifier("speech-transcript-status")

                    if let message = speech.message {
                        Text(message)
                            .foregroundStyle(.secondary)
                        OSOOpenSettingsButton()
                    }

                    transcriptSection(
                        "음성 인식 원문",
                        text: speech.recognizedText,
                        placeholder: "아직 인식된 말이 없어요. 양파카에게 말을 걸어보세요.",
                        identifier: "speech-transcript-recognized"
                    )

                    Text("말하는 동안 텍스트가 실시간으로 바뀌며, 인식 결과에 따라 앞부분도 수정될 수 있어요. 음성 인식이 새로 시작되면 원문이 바뀔 수 있어요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    transcriptSection(
                        "감정 판단에 사용하는 최근 발화",
                        text: intelligence.heardUtterance,
                        placeholder: "아직 전달된 텍스트가 없어요.",
                        identifier: "speech-transcript-ai-input"
                    )
                    transcriptSection(
                        "이번 판단에 새로 추가된 구간",
                        text: intelligence.latestListeningSegment,
                        placeholder: "아직 판단한 구간이 없어요.",
                        identifier: "speech-transcript-latest-segment"
                    )
                    VStack(alignment: .leading, spacing: 8) {
                        Text("실시간 피드백 속도").font(.subheadline.weight(.semibold))
                        Text(intelligence.listeningTimingStatus)
                        Text("최근 표시: \(presentation.listeningFeedbackTiming)")
                        Text(presentation.listeningReactionStatus)
                    }
                    .font(.caption.monospaced())
                    .accessibilityIdentifier("speech-transcript-feedback-timing")
                    Text("AI 판단 입력은 발화 단위로 나뉘어 원문과 다를 수 있어요. AI 서버 수신 여부는 ‘AI 진단’에서 확인할 수 있어요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("전사문")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    private func transcriptSection(_ title: String, text: String, placeholder: String,
                                   identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier(identifier)
        }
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
    @ObservedObject var presentation: OSOEmotionPresentationController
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
                        Text(intelligence.listeningTimingStatus)
                            .font(.caption.monospaced())
                        Text(presentation.listeningFeedbackTiming)
                            .font(.caption.monospaced())
                        Text(presentation.listeningReactionStatus)
                            .accessibilityIdentifier("ai-diagnostics-listening-presentation")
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
                                if let failure = trace.apiFailure {
                                    Text(failure.description)
                                        .font(.subheadline.monospaced().weight(.semibold))
                                        .foregroundStyle(.red)
                                        .accessibilityIdentifier("ai-diagnostics-api-error")
                                    Text(failure.guidance)
                                        .font(.caption)
                                }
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
