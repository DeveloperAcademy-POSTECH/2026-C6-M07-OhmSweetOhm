import SwiftUI

struct OSOEmotionControlView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController
    @StateObject private var handTrackingController = OSOHandTrackingController()
    @StateObject private var greetingInteractionController = OSOGreetingInteractionController()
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
                        if handTrackingController.cameraMessage == nil {
                            Text(handTrackingController.trackingStatus)
                                .accessibilityIdentifier("production-hand-tracking-status")
                        }
                        Text(greetingInteractionController.status)
                            .accessibilityIdentifier("production-greeting-detection-status")
                        Text(greetingInteractionController.fistStatus)
                            .accessibilityIdentifier("production-fist-detection-status")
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

                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(.black.opacity(0.62), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("AI Pet 눈 닫기")
                    .accessibilityIdentifier("production-eye-close")
                }

                Spacer(minLength: 0)

                controls
            }
            .safeAreaPadding(12)
        }
        .persistentSystemOverlays(.hidden)
        .accessibilityIdentifier("production-eye-landscape-screen")
        .task {
            OSOInterfaceOrientationCoordinator.shared.enterEyeLandscape()
            presentationController.presentEmotion(.greeting)
        }
        .task(id: scenePhase) {
            let greeting = greetingInteractionController
            if scenePhase == .active {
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
                    onGreeting: { presentationController.presentEmotion(.greeting) },
                    onAngry: { presentationController.presentEmotion(.angry) },
                    onEmotion: { presentationController.presentEmotion($0) },
                    currentEmotion: presentationController.displayedEmotion
                )
            } else {
                greeting.stop()
                emotionSoundPlayer.stop()
                handTrackingController.stop()
            }
        }
        .onDisappear {
            greetingInteractionController.stop()
            emotionSoundPlayer.stop()
            handTrackingController.stop()
            OSOInterfaceOrientationCoordinator.shared.enableHomeRotation()
        }
        .onChange(of: presentationController.displayedEmotion) { _, emotion in
            greetingInteractionController.intelligence.updateDisplayedEmotion(emotion)
        }
        .onChange(of: presentationController.soundCueID) { _, _ in
            guard scenePhase == .active else { return }
            emotionSoundPlayer.play(presentationController.displayedEmotion) { vocalizing in
                greetingInteractionController.speech.setPetVocalizing(vocalizing)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(OSOEmotion.allCases, id: \.rawValue) { emotion in
                        Button(emotion.title) {
                            greetingInteractionController.intelligence.protectImmediateEmotion(
                                emotion, at: ProcessInfo.processInfo.systemUptime
                            )
                            presentationController.presentEmotion(emotion)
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

            Button("중앙 맞추기", action: handTrackingController.calibrateNeutralCenter)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .disabled(!handTrackingController.canCalibrate)
                .accessibilityHint("손을 두 눈의 가운데 앞에 놓은 뒤 눌러 시선 중앙을 맞춥니다")
                .accessibilityIdentifier("production-gaze-calibrate")

            Button(action: deviceConnectionManager.toggleConnection) {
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
            .accessibilityLabel(deviceConnectionManager.state.buttonTitle)
            .accessibilityIdentifier("production-ble-connection")
        }
        .padding(8)
        .background(.black.opacity(0.62), in: Capsule())
    }

    private func close() {
        dismiss()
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
        }
    }
}
