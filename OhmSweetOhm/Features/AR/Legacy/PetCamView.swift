import ARKit
import AVFoundation
import Combine
import RealityKit
import Speech
import SwiftUI

struct PetCamView: View {
    let onHomeTapped: () -> Void

    @StateObject private var speechController = ARSpeechController()

    var body: some View {
        ZStack {
            ARCameraView()
                .ignoresSafeArea()

            Color.black.opacity(0.04)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            if speechController.isListening {
                listeningGradient
                    .transition(.opacity)
            }

            controls
            transcriptView

            if speechController.isWalkConfirmationPresented {
                walkConfirmationOverlay
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: speechController.isListening)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: speechController.isWalkConfirmationPresented
        )
        .onDisappear {
            speechController.stop()
        }
    }

    private var walkConfirmationOverlay: some View {
        ZStack {
            Color.black.opacity(0.70)
                .ignoresSafeArea()
                .onTapGesture {}

            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Text("산책을 시작할까요?")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 70)

                    Spacer(minLength: 20)

                    VStack(spacing: 10) {
                        walkConfirmationButton(
                            title: "레츠 고고링",
                            background: Color(
                                red: 28 / 255,
                                green: 23 / 255,
                                blue: 25 / 255
                            ),
                            action: speechController.startWalkMode
                        )

                        walkConfirmationButton(
                            title: "아니, 지금은 쉴래",
                            background: Color(
                                red: 251 / 255,
                                green: 151 / 255,
                                blue: 99 / 255
                            ),
                            action: speechController.dismissWalkConfirmation
                        )
                    }
                    .padding(.bottom, 32)
                }

                Button(action: speechController.dismissWalkConfirmation) {
                    Image(systemName: "xmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .padding(.trailing, 14)
                .accessibilityLabel("산책 알림 닫기")
            }
            .frame(width: 336, height: 292)
            .background {
                LinearGradient(
                    colors: [
                        Color(red: 249 / 255, green: 115 / 255, blue: 26 / 255),
                        Color(red: 248 / 255, green: 145 / 255, blue: 43 / 255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    private func walkConfirmationButton(
        title: String,
        background: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 289, height: 56)
                .background(
                    background,
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                )
        }
        .buttonStyle(.plain)
    }

    private var controls: some View {
        VStack {
            HStack {
                VStack(spacing: 16) {
                    circularButton(
                        systemName: "house.fill",
                        accessibilityLabel: "홈으로 돌아가기",
                        action: onHomeTapped
                    )

                    circularButton(
                        systemName: "pawprint.fill",
                        accessibilityLabel: "훈련북",
                        action: {}
                    )
                }

                Spacer()
            }

            Spacer()

            HStack {
                Spacer()

                VStack(spacing: 16) {
                    carrotButton
                    microphoneButton
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }

    private var transcriptView: some View {
        VStack {
            if !speechController.displayedText.isEmpty {
                Text(speechController.displayedText)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(.black.opacity(0.48), in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(.white.opacity(0.18), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 76)
        .padding(.top, 72)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: speechController.displayedText)
    }

    private var listeningGradient: some View {
        VStack(spacing: 0) {
            Spacer()

            LinearGradient(
                colors: [
                    .clear,
                    Color.orange.opacity(0.08),
                    Color.orange.opacity(0.30)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 170)
            .blur(radius: 10)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func circularButton(
        systemName: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }

    private var carrotButton: some View {
        Button(action: {}) {
            Image(systemName: "carrot.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 74, height: 74)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.9), lineWidth: 1)
                }
                .shadow(color: .orange.opacity(0.30), radius: 14, y: 5)
        }
        .buttonStyle(.plain)
        .frame(width: 74, height: 74)
        .contentShape(Circle())
        .accessibilityLabel("간식")
    }

    private var microphoneButton: some View {
        Image(systemName: "mic.fill")
            .font(.system(size: 35, weight: .medium))
            .foregroundStyle(.orange)
            .frame(width: 74, height: 74)
            .background(.ultraThinMaterial, in: Circle())
            .overlay {
                Circle()
                    .stroke(
                        speechController.isListening
                            ? Color.orange.opacity(0.85)
                            : Color.white.opacity(0.9),
                        lineWidth: speechController.isListening ? 2 : 1
                    )
            }
            .shadow(
                color: .orange.opacity(speechController.isListening ? 0.58 : 0.30),
                radius: speechController.isListening ? 20 : 14,
                y: 5
            )
            .scaleEffect(speechController.isListening ? 0.96 : 1)
            .frame(width: 74, height: 74)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        speechController.beginPushToTalk()
                    }
                    .onEnded { _ in
                        speechController.endPushToTalk()
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("음성 인식 마이크")
            .accessibilityHint("누르고 있는 동안 음성을 인식합니다")
    }
}

private struct ARCameraView: UIViewRepresentable {
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(
            frame: .zero,
            cameraMode: .ar,
            automaticallyConfigureSession: false
        )

        guard ARWorldTrackingConfiguration.isSupported else {
            return arView
        }

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.environmentTexturing = .automatic
        arView.session.run(
            configuration,
            options: [.resetTracking, .removeExistingAnchors]
        )
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: Void) {
        uiView.session.pause()
    }
}

@MainActor
private final class ARSpeechController: ObservableObject {
    @Published private(set) var isListening = false
    @Published private(set) var displayedText = ""
    @Published var isWalkConfirmationPresented = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var hasInputTap = false
    private var wantsToListen = false
    private var isPushToTalkPressed = false
    private var isRequestingPermission = false

    func beginPushToTalk() {
        guard !isPushToTalkPressed else { return }
        isPushToTalkPressed = true
        wantsToListen = true
        displayedText = ""

        Task {
            guard !isRequestingPermission else { return }
            isRequestingPermission = true
            let speechAllowed = await requestSpeechPermission()
            let microphoneAllowed = await requestMicrophonePermission()
            isRequestingPermission = false

            guard wantsToListen else { return }
            guard speechAllowed && microphoneAllowed else {
                displayedText = "설정에서 마이크와 음성 인식 권한을 허용해 주세요"
                wantsToListen = false
                return
            }

            startRecognition()
        }
    }

    func endPushToTalk() {
        guard isPushToTalkPressed else { return }
        isPushToTalkPressed = false
        wantsToListen = false

        if isListening {
            finishRecognition()
        }
        processRecognizedText()
    }

    func startWalkMode() {
        isWalkConfirmationPresented = false
        displayedText = "산책 모드를 시작할게요"
    }

    func dismissWalkConfirmation() {
        isWalkConfirmationPresented = false
    }

    func stop() {
        isPushToTalkPressed = false
        wantsToListen = false
        tearDownRecognition()
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    private func startRecognition() {
        guard wantsToListen, recognizer?.isAvailable == true else {
            displayedText = "지금은 음성 인식을 사용할 수 없어요"
            wantsToListen = false
            return
        }

        tearDownRecognition()

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .record,
                mode: .measurement,
                options: [.duckOthers]
            )
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = ["산책", "산책 가자", "같이 걷자"]
            recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0 else {
                displayedText = "마이크를 시작할 수 없어요"
                return
            }

            inputNode.installTap(
                onBus: 0,
                bufferSize: 1_024,
                format: recordingFormat
            ) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            hasInputTap = true

            recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }

                    if let result {
                        self.displayedText = result.bestTranscription.formattedString
                        if self.processRecognizedText() {
                            self.wantsToListen = false
                            self.finishRecognition()
                            return
                        }
                    }

                    if error != nil || result?.isFinal == true {
                        self.finishRecognition()
                    }
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
        } catch {
            tearDownRecognition()
            displayedText = "음성 인식을 시작하지 못했어요"
            wantsToListen = false
        }
    }

    private func finishRecognition() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInputTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false

        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    @discardableResult
    private func processRecognizedText() -> Bool {
        let normalizedText = displayedText.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        let walkKeywordCount = normalizedText
            .components(separatedBy: "산책")
            .count - 1

        if walkKeywordCount >= 2, !isWalkConfirmationPresented {
            isWalkConfirmationPresented = true
            return true
        }
        return false
    }

    private func tearDownRecognition() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInputTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
    }

    private func requestSpeechPermission() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        default:
            return false
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }
}

#Preview {
    PetCamView(onHomeTapped: {})
}
