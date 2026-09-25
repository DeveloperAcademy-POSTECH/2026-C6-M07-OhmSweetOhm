import ARKit
import AVFoundation
import Combine
import RealityKit
import Speech
import SwiftUI

struct PetCamView: View {
    var body: some View {
        ARPetCamExperienceView()
        .background(.black)
        .navigationTitle("AR 모드")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ARPetCamExperienceView: View {
    @StateObject private var controller = PetCamController(usesPushToTalk: true)
    @AppStorage("walk.completed-count.v1") private var completedWalkCount = 0
    @State private var treatDragOffset = CGSize.zero
    @State private var isMicrophonePressed = false

    var body: some View {
        GeometryReader { _ in
            ZStack {
                PetARView(controller: controller)
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    instructionCard
                    Spacer()

                    HStack(alignment: .bottom, spacing: 14) {
                        treatButton
                        listeningButton
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)

                if controller.isWalkReady || controller.isWalkingWithOwner {
                    HStack {
                        Spacer()
                        walkAlongButton
                    }
                    .padding(.trailing, 12)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .coordinateSpace(name: "arPetCam")
            .animation(.spring(response: 0.38, dampingFraction: 0.76), value: controller.isWalkReady)
            .animation(.spring(response: 0.38, dampingFraction: 0.76), value: controller.isWalkingWithOwner)
        }
        .background(.black)
        .task {
            await controller.start()
        }
        .onDisappear {
            controller.stop()
        }
    }

    private var instructionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(controller.isListening ? .red : .secondary)
                    .frame(width: 9, height: 9)

                Text(controller.isListening ? "LIVE · 듣는 중" : "AR 모드")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(controller.isListening ? .red : .secondary)

                Spacer()

                Label("산책 " + String(completedWalkCount) + "회", systemImage: "figure.walk.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.blue.opacity(0.12), in: Capsule())
            }

            Text("마이크를 누른 채 “양파카”, “손”, “산책”이라고 말해보세요")
                .font(.title3.weight(.bold))

            Text(controller.statusMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !controller.lastTranscript.isEmpty {
                Text("들은 말: \(controller.lastTranscript)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private var listeningButton: some View {
        VStack(spacing: 5) {
            Image(systemName: controller.isListening ? "mic.fill" : "mic")
                .font(.title2.bold())

            Text(controller.isListening ? "듣는 중" : "눌러서 말하기")
                .font(.caption.bold())
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(
            controller.isListening ? Color.red.gradient : Color.blue.gradient,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.white.opacity(0.85), lineWidth: 2)
        }
        .scaleEffect(isMicrophonePressed ? 0.96 : 1)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isMicrophonePressed else { return }
                    isMicrophonePressed = true
                    controller.beginPushToTalk()
                }
                .onEnded { _ in
                    isMicrophonePressed = false
                    controller.endPushToTalk()
                }
        )
        .opacity(controller.isResponding ? 0.55 : 1)
        .allowsHitTesting(!controller.isResponding)
        .accessibilityLabel("음성 인식 마이크")
        .accessibilityHint("누르고 있는 동안만 음성을 듣습니다")
    }

    private var treatButton: some View {
        VStack(spacing: 4) {
            Image(systemName: "carrot.fill")
                .font(.title2.weight(.bold))
            Text("간식")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(.white)
        .frame(width: 62, height: 62)
        .background(.orange.gradient, in: Circle())
        .overlay { Circle().stroke(.white.opacity(0.9), lineWidth: 3) }
        .shadow(color: .black.opacity(0.28), radius: 8, y: 5)
        .offset(treatDragOffset)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("arPetCam"))
                .onChanged { value in
                    treatDragOffset = value.translation
                    controller.updateTreatThrow(translation: value.translation)
                }
                .onEnded { value in
                    controller.throwTreat(dragDistance: hypot(
                        value.translation.width,
                        value.translation.height
                    ))
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.68)) {
                        treatDragOffset = .zero
                    }
                }
        )
        .accessibilityLabel("양파카 간식")
        .accessibilityHint("원하는 방향으로 드래그한 뒤 놓으면 간식을 던집니다")
        .accessibilityAction(named: "간식 주기") {
            controller.throwTreat(dragDistance: 100)
        }
        .zIndex(5)
    }

    private var walkAlongButton: some View {
        Button {
            controller.toggleWalkAlong()
        } label: {
            VStack(spacing: 7) {
                Image(systemName: controller.isWalkingWithOwner ? "pause.fill" : "figure.walk.motion")
                    .font(.title2.weight(.bold))
                Text(controller.isWalkingWithOwner ? "산책 멈춤" : "산책")
                    .font(.caption.weight(.heavy))
            }
            .foregroundStyle(.white)
            .frame(width: 76, height: 76)
            .background(
                controller.isWalkingWithOwner ? Color.red.gradient : Color.green.gradient,
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.9), lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.28), radius: 8, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            controller.isWalkingWithOwner
                ? "양파카와 걷기를 멈춥니다"
                : "양파카가 주인을 따라 자유롭게 걷기 시작합니다"
        )
    }
}


@MainActor
private protocol PetCamSceneCoordinating: AnyObject {
    var isPetNearCamera: Bool { get }
    var isPetLookingAtCamera: Bool { get }

    func startSession()
    func pauseSession()
    func walkPetToCamera(
        onArrival: @escaping @MainActor () -> Void
    ) -> Bool
    func movePetCloser()
    func waveRightPaw()
    func tiltHead()
    func celebrateWalk()
    func throwTreatToPet()
    func startFollowingOwner()
    func stopFollowingOwner()
}

@MainActor
private final class PetCamController: ObservableObject {
    @Published var statusMessage = "카메라를 준비하고 있어요"
    @Published var lastTranscript = ""
    @Published var isListening = false
    @Published var isResponding = false
    @Published var isWalkReady = false
    @Published var isWalkingWithOwner = false

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let speechAudioEngine = AVAudioEngine()
    private let petVoice = AlienAlpacaVoice()

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var activeRecognitionID: UUID?
    private var hasInputTap = false
    private var isActive = false
    private var restartTask: Task<Void, Never>?
    private var speechCommandTask: Task<Void, Never>?
    private var recognitionCycleTask: Task<Void, Never>?
    private var isPerformingTimedReset = false
    private var lastWakeTime = Date.distantPast
    private var lastUnknownReactionTime = Date.distantPast
    private weak var sceneCoordinator: (any PetCamSceneCoordinating)?
    private let requiresCameraPermission: Bool
    private let usesPushToTalk: Bool

    init(
        requiresCameraPermission: Bool = true,
        usesPushToTalk: Bool = false
    ) {
        self.requiresCameraPermission = requiresCameraPermission
        self.usesPushToTalk = usesPushToTalk
    }

    func attach(sceneCoordinator: any PetCamSceneCoordinating) {
        self.sceneCoordinator = sceneCoordinator
    }

    func start() async {
        guard !isActive else { return }
        isActive = true

        let cameraAllowed: Bool
        if requiresCameraPermission {
            cameraAllowed = await requestCameraPermission()
        } else {
            cameraAllowed = true
        }
        let speechAllowed = await requestSpeechPermission()
        let microphoneAllowed = await requestMicrophonePermission()

        guard isActive else { return }
        guard cameraAllowed && speechAllowed && microphoneAllowed else {
            statusMessage = requiresCameraPermission
                ? "설정에서 카메라, 마이크와 음성 인식 권한을 허용해 주세요"
                : "설정에서 마이크와 음성 인식 권한을 허용해 주세요"
            return
        }

        sceneCoordinator?.startSession()
        if usesPushToTalk {
            statusMessage = "마이크 버튼을 누른 뒤 양파카를 불러보세요"
        } else {
            startListening()
        }
    }

    func stop() {
        isActive = false
        restartTask?.cancel()
        restartTask = nil
        speechCommandTask?.cancel()
        speechCommandTask = nil
        recognitionCycleTask?.cancel()
        recognitionCycleTask = nil
        isPerformingTimedReset = false
        isWalkReady = false
        isWalkingWithOwner = false
        stopListening(deactivateSession: true)
        petVoice.stop()
        sceneCoordinator?.pauseSession()
    }

    func beginPushToTalk() {
        guard usesPushToTalk, !isResponding, !isListening else { return }
        isActive = true
        lastTranscript = ""
        startListening()
    }

    func endPushToTalk() {
        guard usesPushToTalk, isListening else { return }

        let recognizedTranscript = lastTranscript
        stopListening(deactivateSession: true)
        let didHandleSpeech = process(
            transcript: recognizedTranscript,
            isFinal: true
        )
        lastTranscript = ""

        if !didHandleSpeech, !isResponding {
            statusMessage = "마이크를 누른 채 다시 말해 주세요"
        }
    }

    func petDidAppear() {
        if !isResponding {
            statusMessage = usesPushToTalk
                ? "양파카가 방을 걷고 있어요. 마이크를 누르고 불러보세요"
                : "양파카가 방 안을 천천히 걸어 다니고 있어요"
        }
    }

    func sceneFailed(message: String) {
        statusMessage = message
    }

    private func requestCameraPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }

    private func requestSpeechPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private func startListening() {
        guard isActive, !isResponding, !speechAudioEngine.isRunning else { return }
        isPerformingTimedReset = false
        guard speechRecognizer?.isAvailable == true else {
            statusMessage = "지금은 한국어 음성 인식을 사용할 수 없어요"
            return
        }

        tearDownRecognition()

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker, .duckOthers]
            )
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = [
                "양파카",
                "양파카 손",
                "손",
                "앞발",
                "산책",
                "산책 가자",
                "같이 걷자"
            ]
            recognitionRequest = request
            let recognitionID = UUID()
            activeRecognitionID = recognitionID

            let inputNode = speechAudioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else {
                statusMessage = "마이크 입력을 시작할 수 없어요"
                return
            }

            inputNode.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            hasInputTap = true

            recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self,
                          self.activeRecognitionID == recognitionID else { return }

                    if let result {
                        let transcript = result.bestTranscription.formattedString
                        self.lastTranscript = transcript
                        if !self.usesPushToTalk {
                            self.scheduleCommandProcessing(
                                transcript: transcript,
                                isFinal: result.isFinal
                            )
                        }
                    }

                    if (error != nil || result?.isFinal == true),
                       !self.isPerformingTimedReset,
                       !self.usesPushToTalk {
                        self.scheduleRecognitionRestart()
                    }
                }
            }

            speechAudioEngine.prepare()
            try speechAudioEngine.start()
            isListening = true
            statusMessage = usesPushToTalk
                ? "듣고 있어요. 버튼을 놓으면 처리할게요"
                : "듣고 있어요. 양파카를 불러보세요"
            if !usesPushToTalk {
                scheduleTimedRecognitionReset()
            }
        } catch {
            tearDownRecognition()
            statusMessage = "음성 인식을 시작하지 못했어요"
        }
    }

    private func scheduleTimedRecognitionReset() {
        recognitionCycleTask?.cancel()
        recognitionCycleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled,
                  let self,
                  self.isActive,
                  self.isListening,
                  !self.isResponding else { return }

            let pendingTranscript = self.lastTranscript
            if !pendingTranscript.isEmpty {
                self.process(transcript: pendingTranscript, isFinal: true)
            }
            guard !self.isResponding else { return }

            self.isPerformingTimedReset = true
            self.lastTranscript = ""
            self.restartTask?.cancel()
            self.tearDownRecognition()
            self.restartTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled, let self, self.isActive else { return }
                self.startListening()
            }
        }
    }

    private func scheduleCommandProcessing(transcript: String, isFinal: Bool) {
        speechCommandTask?.cancel()

        if isFinal {
            process(transcript: transcript, isFinal: true)
            return
        }

        speechCommandTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled, let self, self.isActive else { return }
            self.process(transcript: transcript, isFinal: false)
        }
    }

    @discardableResult
    private func process(transcript: String, isFinal: Bool) -> Bool {
        let normalized = transcript.filter { !$0.isWhitespace && !$0.isPunctuation }
        guard !normalized.isEmpty else { return false }
        guard Date().timeIntervalSince(lastWakeTime) > 1.2 else { return false }

        if normalized.contains("손") || normalized.contains("앞발") {
            lastWakeTime = Date()
            respondToPawCommand()
            return true
        }

        if understandsWalkCommand(normalized) {
            lastWakeTime = Date()
            respondToWalkCommand()
            return true
        }

        if normalized.contains("양파카") {
            lastWakeTime = Date()
            respondToName()
            return true
        }

        guard isFinal,
              Date().timeIntervalSince(lastUnknownReactionTime) > 2,
              sceneCoordinator?.isPetLookingAtCamera == true else { return false }
        lastUnknownReactionTime = Date()
        respondToUnknownSpeech()
        return true
    }

    private func understandsWalkCommand(_ normalized: String) -> Bool {
        if normalized.contains("산책") {
            return true
        }

        let completedWalkCount = UserDefaults.standard.integer(
            forKey: "walk.completed-count.v1"
        )
        if completedWalkCount >= 3,
           ["같이걷자", "걸으러가자"].contains(where: normalized.contains) {
            return true
        }
        if completedWalkCount >= 7,
           ["걷자", "나가자", "바람쐬자"].contains(where: normalized.contains) {
            return true
        }
        return false
    }

    private func respondToPawCommand() {
        guard let sceneCoordinator else { return }
        guard sceneCoordinator.isPetNearCamera else {
            statusMessage = "손을 내밀기엔 너무 멀어요. 먼저 양파카를 불러주세요"
            sceneCoordinator.tiltHead()
            return
        }

        statusMessage = "양파카가 한쪽 손을 파닥파닥 내밀어요!"
        sceneCoordinator.waveRightPaw()
        petVoice.play()
    }

    private func respondToWalkCommand() {
        guard !isWalkingWithOwner else {
            statusMessage = "양파카가 이미 당신을 따라 산책하고 있어요"
            return
        }
        guard !isResponding, let sceneCoordinator else { return }
        isResponding = true
        restartTask?.cancel()
        stopListening(deactivateSession: false)
        statusMessage = "산책이라는 말을 알아듣고 신나게 달려와요!"

        if sceneCoordinator.isPetNearCamera {
            sceneCoordinator.movePetCloser()
            sceneCoordinator.celebrateWalk()
            petVoice.play()
            isWalkReady = true
            resumeListening(
                after: .seconds(2.8),
                status: "오른쪽 산책 버튼을 누르면 함께 걷기 시작해요"
            )
            return
        }

        let started = sceneCoordinator.walkPetToCamera { [weak self, weak sceneCoordinator] in
            guard let self, self.isActive else { return }
            sceneCoordinator?.celebrateWalk()
            self.petVoice.play()
            self.isWalkReady = true
            self.resumeListening(
                after: .seconds(2.8),
                status: "오른쪽 산책 버튼을 누르면 함께 걷기 시작해요"
            )
        }

        if !started {
            isResponding = false
            statusMessage = "양파카의 위치를 찾는 중이에요. 잠시 후 다시 말해주세요"
            resumeListening(after: .milliseconds(450))
        }
    }

    private func respondToUnknownSpeech() {
        statusMessage = "잘 못 알아들었는지 양파카가 고개를 갸우뚱해요"
        sceneCoordinator?.tiltHead()
    }

    func updateTreatThrow(translation: CGSize) {
        let distance = hypot(translation.width, translation.height)
        if distance >= 56 {
            statusMessage = "이제 손을 놓으면 간식이 날아가요!"
        }
    }

    func throwTreat(dragDistance: CGFloat) {
        guard dragDistance >= 56 else {
            statusMessage = "간식을 조금 더 멀리 드래그해서 던져주세요"
            return
        }
        performTreatReaction()
    }

    private func performTreatReaction() {
        statusMessage = "간식을 던졌어요! 양파카가 점프해서 받아먹어요"
        sceneCoordinator?.throwTreatToPet()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func toggleWalkAlong() {
        guard let sceneCoordinator else { return }

        if isWalkingWithOwner {
            sceneCoordinator.stopFollowingOwner()
            isWalkingWithOwner = false
            isWalkReady = true
            statusMessage = "산책을 잠시 멈췄어요. 다시 시작할 수 있어요"
            return
        }

        guard isWalkReady else { return }
        isWalkReady = false
        isWalkingWithOwner = true
        sceneCoordinator.startFollowingOwner()
        statusMessage = "양파카가 당신을 따라 걷다가 가끔 주변을 탐색해요"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func walkingBehaviorDidChange(isExploring: Bool) {
        guard isWalkingWithOwner else { return }
        statusMessage = isExploring
            ? "양파카가 잠깐 옆길을 궁금해해요"
            : "양파카가 당신의 움직임을 따라 걷고 있어요"
    }

    private func respondToName() {
        guard !isResponding else { return }
        isResponding = true
        restartTask?.cancel()
        stopListening(deactivateSession: false)

        guard let sceneCoordinator else {
            isResponding = false
            statusMessage = "양파카의 위치를 찾는 중이에요. 잠시 후 다시 불러주세요"
            resumeListening(after: .milliseconds(400))
            return
        }

        if sceneCoordinator.isPetNearCamera {
            statusMessage = "양파카가 더 가까이 오며 대답하고 있어요!"
            sceneCoordinator.movePetCloser()
            petVoice.play()
            resumeListening(
                after: .seconds(1.5),
                status: "양파카가 카메라 앞에서 눈을 맞추고 있어요"
            )
        } else {
            statusMessage = "양파카가 걸어서 카메라 앞으로 오고 있어요"
            let started = sceneCoordinator.walkPetToCamera { [weak self] in
                guard let self, self.isActive else { return }
                self.isResponding = false
                self.statusMessage = "양파카가 바로 앞에 왔어요. 다시 이름을 불러보세요"
                self.resumeListening(after: .milliseconds(350))
            }

            if !started {
                isResponding = false
                statusMessage = "양파카의 위치를 찾는 중이에요. 잠시 후 다시 불러주세요"
                resumeListening(after: .milliseconds(400))
            }
        }
    }

    private func resumeListening(
        after delay: Duration,
        status: String? = nil
    ) {
        restartTask?.cancel()
        restartTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.isActive else { return }
            self.isResponding = false
            if let status, !self.isWalkingWithOwner {
                self.statusMessage = status
            }
            if self.usesPushToTalk {
                self.lastTranscript = ""
                try? AVAudioSession.sharedInstance().setActive(
                    false,
                    options: .notifyOthersOnDeactivation
                )
            } else {
                self.startListening()
            }
        }
    }

    private func scheduleRecognitionRestart() {
        guard isActive, !isResponding else { return }
        restartTask?.cancel()
        tearDownRecognition()

        if usesPushToTalk {
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
            statusMessage = "다시 부르려면 마이크 버튼을 눌러 주세요"
            return
        }

        restartTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self, self.isActive, !self.isResponding else { return }
            self.startListening()
        }
    }

    private func stopListening(deactivateSession: Bool) {
        restartTask?.cancel()
        restartTask = nil
        tearDownRecognition()

        if deactivateSession {
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        }
    }

    private func tearDownRecognition() {
        recognitionCycleTask?.cancel()
        recognitionCycleTask = nil
        speechCommandTask?.cancel()
        speechCommandTask = nil

        if speechAudioEngine.isRunning {
            speechAudioEngine.stop()
        }

        if hasInputTap {
            speechAudioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
        activeRecognitionID = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
    }
}

private struct PetARView: UIViewRepresentable {
    let controller: PetCamController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(
            frame: .zero,
            cameraMode: .ar,
            automaticallyConfigureSession: false
        )
        context.coordinator.install(in: arView)
        controller.attach(sceneCoordinator: context.coordinator)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.pauseSession()
    }

    @MainActor
    final class Coordinator: NSObject, ARSessionDelegate, PetCamSceneCoordinating {
        private weak var controller: PetCamController?
        private weak var arView: ARView?

        private var petEntity: Entity?
        private var worldAnchor: AnchorEntity?
        private var petRoot: Entity?
        private var petRestingTransform = Transform.identity
        private var movementTask: Task<Void, Never>?
        private var pawTask: Task<Void, Never>?
        private var expressionTask: Task<Void, Never>?
        private var earTask: Task<Void, Never>?
        private var treatTask: Task<Void, Never>?
        private var anchorMovement: AnimationPlaybackController?
        private var roamingCenter: SIMD3<Float>?
        private var currentPetPosition = SIMD3<Float>.zero
        private var floorHeight: Float = 0
        private var approachLevel = 0
        private var placementFrameCount = 0
        private var isFollowingOwner = false

        private let approachDistances: [Float] = [0.48, 0.32, 0.22, 0.16]
        private let roamingOffsets: [SIMD2<Float>] = [
            SIMD2<Float>(0.42, 0.16),
            SIMD2<Float>(0.18, -0.34),
            SIMD2<Float>(-0.36, -0.18),
            SIMD2<Float>(-0.24, 0.30),
            SIMD2<Float>(0.10, 0.38)
        ]

        init(controller: PetCamController) {
            self.controller = controller
        }

        func install(in arView: ARView) {
            self.arView = arView

            do {
                let pet = try Entity.load(named: "Sheep")
                normalizeSize(of: pet)
                petRestingTransform = pet.transform
                petEntity = pet
            } catch {
                controller?.sceneFailed(message: "Sheep.usdz 캐릭터를 불러오지 못했어요")
            }
        }

        func startSession() {
            guard ARWorldTrackingConfiguration.isSupported else {
                controller?.sceneFailed(message: "이 기기는 AR 월드 트래킹을 지원하지 않아요")
                return
            }
            guard petEntity != nil, let arView else { return }

            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal]
            configuration.environmentTexturing = .automatic
            arView.session.delegate = self
            arView.session.run(
                configuration,
                options: [.resetTracking, .removeExistingAnchors]
            )
        }

        func pauseSession() {
            isFollowingOwner = false
            movementTask?.cancel()
            movementTask = nil
            pawTask?.cancel()
            expressionTask?.cancel()
            earTask?.cancel()
            treatTask?.cancel()
            pawTask = nil
            expressionTask = nil
            earTask = nil
            treatTask = nil
            anchorMovement?.stop()
            anchorMovement = nil
            arView?.session.pause()
        }

        nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
            guard case .normal = frame.camera.trackingState else { return }
            let cameraTransform = frame.camera.transform

            Task { @MainActor [weak self] in
                self?.placePetIfNeeded(cameraTransform: cameraTransform)
            }
        }

        nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
            Task { @MainActor [weak self] in
                self?.controller?.sceneFailed(
                    message: "AR 공간 추적을 시작하지 못했어요"
                )
            }
        }

        var isPetNearCamera: Bool {
            guard let cameraTransform = arView?.session.currentFrame?.camera.transform else {
                return false
            }

            let cameraPosition = position(from: cameraTransform)
            let delta = SIMD2<Float>(
                currentPetPosition.x - cameraPosition.x,
                currentPetPosition.z - cameraPosition.z
            )
            return approachLevel > 0 && simd_length(delta) < 0.62
        }

        var isPetLookingAtCamera: Bool {
            guard let petRoot,
                  let cameraTransform = arView?.session.currentFrame?.camera.transform else {
                return false
            }

            let cameraPosition = position(from: cameraTransform)
            var directionToCamera = cameraPosition - currentPetPosition
            directionToCamera.y = 0
            guard simd_length_squared(directionToCamera) > 0.0001 else { return true }

            var petForward = petRoot.transform.rotation.act(
                SIMD3<Float>(0, 0, 1)
            )
            petForward.y = 0
            guard simd_length_squared(petForward) > 0.0001 else { return false }

            let facingAmount = simd_dot(
                simd_normalize(petForward),
                simd_normalize(directionToCamera)
            )
            return facingAmount >= 0.65
        }

        func walkPetToCamera(
            onArrival: @escaping @MainActor () -> Void
        ) -> Bool {
            guard let anchor = petRoot,
                  let cameraTransform = arView?.session.currentFrame?.camera.transform else {
                return false
            }

            let cameraPosition = position(from: cameraTransform)
            let forward = horizontalForward(from: cameraTransform)
            var destination = cameraPosition + forward * approachDistances[0]
            destination.y = floorHeight

            movementTask?.cancel()
            movementTask = Task { @MainActor [weak self, weak anchor] in
                guard let self, let anchor else { return }
                let arrived = await self.walk(
                    anchor: anchor,
                    to: destination,
                    speed: 0.58
                )
                guard arrived, !Task.isCancelled else { return }

                let latestCameraPosition = self.currentCameraPosition ?? cameraPosition
                anchor.transform = self.facingTransform(
                    position: destination,
                    target: latestCameraPosition
                )
                self.currentPetPosition = destination
                self.approachLevel = 1
                self.lowerPetToGround()
                onArrival()
            }
            return true
        }

        func movePetCloser() {
            guard let anchor = petRoot,
                  approachLevel > 0,
                  let cameraTransform = arView?.session.currentFrame?.camera.transform else {
                return
            }

            let nextLevel = min(approachLevel + 1, approachDistances.count)
            let cameraPosition = position(from: cameraTransform)

            guard nextLevel != approachLevel else {
                anchor.transform = facingTransform(
                    position: currentPetPosition,
                    target: cameraPosition
                )
                return
            }

            let forward = horizontalForward(from: cameraTransform)
            var destination = cameraPosition + forward * approachDistances[nextLevel - 1]
            destination.y = floorHeight

            movementTask?.cancel()
            movementTask = Task { @MainActor [weak self, weak anchor] in
                guard let self, let anchor else { return }
                let arrived = await self.walk(
                    anchor: anchor,
                    to: destination,
                    speed: 0.28
                )
                guard arrived, !Task.isCancelled else { return }

                let latestCameraPosition = self.currentCameraPosition ?? cameraPosition
                anchor.transform = self.facingTransform(
                    position: destination,
                    target: latestCameraPosition
                )
                self.currentPetPosition = destination
                self.approachLevel = nextLevel
                self.lowerPetToGround()
            }
        }

        func waveRightPaw() {
            guard let arm = petEntity?.findEntity(named: "Arm_R") else { return }
            pawTask?.cancel()
            let restingTransform = arm.transform

            pawTask = Task { @MainActor [weak self, weak arm] in
                guard let self, let arm else { return }

                var raised = restingTransform
                raised.translation.y += 0.035
                raised.translation.z += 0.025
                raised.rotation = simd_quatf(
                    angle: -0.78,
                    axis: SIMD3<Float>(0, 0, 1)
                ) * restingTransform.rotation

                for index in 0..<6 {
                    guard !Task.isCancelled else { return }
                    var flap = raised
                    flap.rotation = simd_quatf(
                        angle: index.isMultiple(of: 2) ? -0.24 : 0.18,
                        axis: SIMD3<Float>(1, 0, 0)
                    ) * raised.rotation
                    arm.move(
                        to: flap,
                        relativeTo: arm.parent,
                        duration: 0.16,
                        timingFunction: .easeInOut
                    )
                    try? await Task.sleep(for: .milliseconds(165))
                }

                arm.move(
                    to: restingTransform,
                    relativeTo: arm.parent,
                    duration: 0.24,
                    timingFunction: .easeOut
                )
                self.pawTask = nil
            }
        }

        func tiltHead() {
            guard let headRoot = petEntity?.findEntity(named: "Sheep_ROOT") else { return }
            expressionTask?.cancel()
            let resting = headRoot.transform

            expressionTask = Task { @MainActor [weak self, weak headRoot] in
                guard let self, let headRoot else { return }
                var tilted = resting
                tilted.rotation = simd_quatf(
                    angle: 0.20,
                    axis: SIMD3<Float>(0, 0, 1)
                ) * resting.rotation
                headRoot.move(
                    to: tilted,
                    relativeTo: headRoot.parent,
                    duration: 0.32,
                    timingFunction: .easeInOut
                )
                try? await Task.sleep(for: .milliseconds(620))
                guard !Task.isCancelled else { return }
                headRoot.move(
                    to: resting,
                    relativeTo: headRoot.parent,
                    duration: 0.3,
                    timingFunction: .easeInOut
                )
                self.expressionTask = nil
            }
        }

        func celebrateWalk() {
            guard let leftEar = petEntity?.findEntity(named: "Ear_L"),
                  let rightEar = petEntity?.findEntity(named: "Ear_R") else { return }
            earTask?.cancel()
            let leftResting = leftEar.transform
            let rightResting = rightEar.transform

            earTask = Task { @MainActor [weak self, weak leftEar, weak rightEar] in
                guard let self, let leftEar, let rightEar else { return }

                for index in 0..<12 {
                    guard !Task.isCancelled else { return }
                    let angle: Float = index.isMultiple(of: 2) ? 0.42 : -0.28
                    var left = leftResting
                    var right = rightResting
                    left.rotation = simd_quatf(
                        angle: angle,
                        axis: SIMD3<Float>(0, 0, 1)
                    ) * leftResting.rotation
                    right.rotation = simd_quatf(
                        angle: -angle,
                        axis: SIMD3<Float>(0, 0, 1)
                    ) * rightResting.rotation
                    leftEar.move(
                        to: left,
                        relativeTo: leftEar.parent,
                        duration: 0.18,
                        timingFunction: .easeInOut
                    )
                    rightEar.move(
                        to: right,
                        relativeTo: rightEar.parent,
                        duration: 0.18,
                        timingFunction: .easeInOut
                    )
                    try? await Task.sleep(for: .milliseconds(185))
                }

                leftEar.move(
                    to: leftResting,
                    relativeTo: leftEar.parent,
                    duration: 0.2,
                    timingFunction: .easeOut
                )
                rightEar.move(
                    to: rightResting,
                    relativeTo: rightEar.parent,
                    duration: 0.2,
                    timingFunction: .easeOut
                )
                self.earTask = nil
            }
        }

        func startFollowingOwner() {
            guard let anchor = petRoot else { return }
            isFollowingOwner = true
            approachLevel = 1
            movementTask?.cancel()

            movementTask = Task { @MainActor [weak self, weak anchor] in
                guard let self, let anchor else { return }
                var movementIndex = 0

                while !Task.isCancelled, self.isFollowingOwner {
                    guard let cameraTransform = self.arView?.session.currentFrame?.camera.transform else {
                        try? await Task.sleep(for: .milliseconds(250))
                        continue
                    }

                    movementIndex += 1
                    let isExploring = movementIndex.isMultiple(of: 4)
                    let cameraPosition = self.position(from: cameraTransform)
                    let forward = self.horizontalForward(from: cameraTransform)
                    let right = self.horizontalRight(from: cameraTransform)
                    let forwardDistance: Float = isExploring
                        ? Float.random(in: 0.70...1.05)
                        : Float.random(in: 0.55...0.78)
                    let sideDistance: Float = isExploring
                        ? Float.random(in: -0.58...0.58)
                        : Float.random(in: -0.20...0.20)
                    var destination = cameraPosition
                        + forward * forwardDistance
                        + right * sideDistance
                    destination.y = self.floorHeight

                    self.controller?.walkingBehaviorDidChange(isExploring: isExploring)
                    let arrived = await self.walk(
                        anchor: anchor,
                        to: destination,
                        speed: isExploring ? 0.34 : 0.52
                    )
                    guard arrived, !Task.isCancelled, self.isFollowingOwner else { return }
                    self.lowerPetToGround()

                    let pause = isExploring ? 0.9 : 0.28
                    try? await Task.sleep(for: .seconds(pause))
                }
            }
        }

        func stopFollowingOwner() {
            isFollowingOwner = false
            movementTask?.cancel()
            movementTask = nil
            anchorMovement?.stop()
            lowerPetToGround()
            roamingCenter = currentPetPosition
            startRoaming()
        }

        func throwTreatToPet() {
            guard let arView,
                  let cameraTransform = arView.session.currentFrame?.camera.transform,
                  let worldAnchor else { return }

            treatTask?.cancel()
            let shouldResumeFollowing = isFollowingOwner
            movementTask?.cancel()
            movementTask = nil
            anchorMovement?.stop()
            let cameraPosition = position(from: cameraTransform)
            let cameraForward = horizontalForward(from: cameraTransform)
            let cameraRight = horizontalRight(from: cameraTransform)
            let start = cameraPosition
                + cameraForward * 0.18
                - cameraRight * 0.16
                + SIMD3<Float>(0, -0.16, 0)
            let target = currentPetPosition + SIMD3<Float>(0, 0.36, 0)
            var apex = (start + target) * 0.5
            apex.y += 0.16
            let snack = ModelEntity(
                mesh: .generateSphere(radius: 0.028),
                materials: [SimpleMaterial(color: .orange, isMetallic: false)]
            )
            snack.position = start
            worldAnchor.addChild(snack)

            treatTask = Task { @MainActor [weak self, weak snack] in
                guard let self, let snack else { return }
                snack.move(
                    to: Transform(translation: apex),
                    relativeTo: nil,
                    duration: 0.26,
                    timingFunction: .easeOut
                )
                try? await Task.sleep(for: .milliseconds(265))
                guard !Task.isCancelled else {
                    snack.removeFromParent()
                    return
                }

                guard let pet = self.petEntity else { return }
                var catchPose = self.petRestingTransform
                catchPose.translation.y += 0.16
                catchPose.scale *= SIMD3<Float>(repeating: 1.08)
                pet.move(
                    to: catchPose,
                    relativeTo: self.petRoot,
                    duration: 0.22,
                    timingFunction: .easeOut
                )
                snack.move(
                    to: Transform(translation: target),
                    relativeTo: nil,
                    duration: 0.25,
                    timingFunction: .easeIn
                )
                try? await Task.sleep(for: .milliseconds(255))
                guard !Task.isCancelled else {
                    snack.removeFromParent()
                    return
                }

                snack.removeFromParent()
                pet.move(
                    to: self.petRestingTransform,
                    relativeTo: self.petRoot,
                    duration: 0.30,
                    timingFunction: .easeInOut
                )
                try? await Task.sleep(for: .milliseconds(310))
                if shouldResumeFollowing, self.isFollowingOwner {
                    self.startFollowingOwner()
                }
                self.treatTask = nil
            }
        }

        private func placePetIfNeeded(cameraTransform: simd_float4x4) {
            guard petRoot == nil,
                  let pet = petEntity,
                  let arView else { return }

            placementFrameCount += 1
            let cameraPosition = position(from: cameraTransform)
            let cameraForward = horizontalForward(from: cameraTransform)
            let raycastPoint = CGPoint(
                x: arView.bounds.midX,
                y: arView.bounds.height * 0.72
            )

            var startPosition: SIMD3<Float>
            if let floorResult = arView.raycast(
                from: raycastPoint,
                allowing: .estimatedPlane,
                alignment: .horizontal
            ).first {
                startPosition = position(from: floorResult.worldTransform)
            } else {
                guard placementFrameCount >= 60 else {
                    controller?.sceneFailed(
                        message: "바닥을 찾는 중이에요. 카메라를 천천히 움직여 주세요"
                    )
                    return
                }
                startPosition = cameraPosition + cameraForward * 1.35
                startPosition.y = cameraPosition.y - 0.45
            }

            floorHeight = startPosition.y
            roamingCenter = startPosition
            currentPetPosition = startPosition

            let anchor = AnchorEntity(world: .zero)
            let petRoot = Entity()
            petRoot.transform = facingTransform(
                position: startPosition,
                target: cameraPosition
            )
            petRoot.addChild(pet)
            anchor.addChild(petRoot)
            arView.scene.addAnchor(anchor)
            worldAnchor = anchor
            self.petRoot = petRoot

            controller?.petDidAppear()
            startRoaming()
        }

        private func startRoaming() {
            guard let center = roamingCenter else { return }
            isFollowingOwner = false
            approachLevel = 0
            movementTask?.cancel()

            movementTask = Task { @MainActor [weak self] in
                guard let self else { return }

                while !Task.isCancelled {
                    for offset in self.roamingOffsets {
                        guard !Task.isCancelled, let anchor = self.petRoot else {
                            return
                        }

                        let destination = SIMD3<Float>(
                            center.x + offset.x,
                            self.floorHeight,
                            center.z + offset.y
                        )
                        let arrived = await self.walk(
                            anchor: anchor,
                            to: destination,
                            speed: 0.20
                        )
                        guard arrived, !Task.isCancelled else { return }
                        self.lowerPetToGround()
                        try? await Task.sleep(for: .milliseconds(550))
                    }
                }
            }
        }

        private func walk(
            anchor: Entity,
            to destination: SIMD3<Float>,
            speed: Float
        ) async -> Bool {
            guard let pet = petEntity else { return false }

            let start = currentPetPosition
            let horizontalDelta = SIMD2<Float>(
                destination.x - start.x,
                destination.z - start.z
            )
            let distance = simd_length(horizontalDelta)
            guard distance > 0.01 else { return true }

            let lookTarget = destination + SIMD3<Float>(
                horizontalDelta.x,
                0,
                horizontalDelta.y
            )
            let stepDuration = 0.16
            let stepLength = max(0.01, speed * Float(stepDuration))
            let stepCount = max(1, Int(ceil(distance / stepLength)))

            anchorMovement?.stop()
            anchor.transform = facingTransform(
                position: start,
                target: lookTarget
            )

            for step in 1...stepCount {
                guard !Task.isCancelled else { return false }

                let progress = Float(step) / Float(stepCount)
                var stepPosition = start + (destination - start) * progress
                stepPosition.y = floorHeight
                currentPetPosition = stepPosition

                anchorMovement = anchor.move(
                    to: facingTransform(
                        position: stepPosition,
                        target: lookTarget
                    ),
                    relativeTo: nil,
                    duration: stepDuration,
                    timingFunction: .linear
                )

                var walkingPose = petRestingTransform
                walkingPose.translation.y += step.isMultiple(of: 2) ? 0.012 : 0.030
                let sway: Float = step.isMultiple(of: 2) ? -0.028 : 0.028
                walkingPose.rotation = simd_quatf(
                    angle: sway,
                    axis: SIMD3<Float>(0, 0, 1)
                ) * petRestingTransform.rotation
                pet.move(
                    to: walkingPose,
                    relativeTo: anchor,
                    duration: stepDuration * 0.82,
                    timingFunction: .easeInOut
                )

                try? await Task.sleep(for: .seconds(stepDuration))
            }

            guard !Task.isCancelled else { return false }
            currentPetPosition = destination
            return true
        }

        private var currentCameraPosition: SIMD3<Float>? {
            guard let transform = arView?.session.currentFrame?.camera.transform else {
                return nil
            }
            return position(from: transform)
        }

        private func lowerPetToGround() {
            guard let pet = petEntity else { return }
            pet.move(
                to: petRestingTransform,
                relativeTo: petRoot,
                duration: 0.12,
                timingFunction: .easeOut
            )
        }

        private func normalizeSize(of entity: Entity) {
            let bounds = entity.visualBounds(relativeTo: entity)
            let longestSide = max(
                bounds.extents.x,
                max(bounds.extents.y, bounds.extents.z)
            )
            guard longestSide > 0 else { return }

            let targetSize: Float = 0.46
            let uniformScale = targetSize / longestSide
            entity.scale = SIMD3<Float>(repeating: uniformScale)
            entity.position.y -= bounds.min.y * uniformScale + 0.055
            if #available(iOS 18.0, *) {
                entity.components.set(GroundingShadowComponent(castsShadow: true))
            }
        }

        private func position(from transform: simd_float4x4) -> SIMD3<Float> {
            SIMD3<Float>(
                transform.columns.3.x,
                transform.columns.3.y,
                transform.columns.3.z
            )
        }

        private func horizontalForward(from transform: simd_float4x4) -> SIMD3<Float> {
            var forward = SIMD3<Float>(
                -transform.columns.2.x,
                0,
                -transform.columns.2.z
            )
            if simd_length_squared(forward) < 0.0001 {
                forward = SIMD3<Float>(0, 0, -1)
            }
            return simd_normalize(forward)
        }

        private func horizontalRight(from transform: simd_float4x4) -> SIMD3<Float> {
            var right = SIMD3<Float>(
                transform.columns.0.x,
                0,
                transform.columns.0.z
            )
            if simd_length_squared(right) < 0.0001 {
                right = SIMD3<Float>(1, 0, 0)
            }
            return simd_normalize(right)
        }

        private func facingTransform(
            position: SIMD3<Float>,
            target: SIMD3<Float>
        ) -> Transform {
            let direction = target - position
            let yaw = atan2(direction.x, direction.z)

            return Transform(
                scale: .one,
                rotation: simd_quatf(
                    angle: yaw,
                    axis: SIMD3<Float>(0, 1, 0)
                ),
                translation: position
            )
        }
    }
}

/// 짧은 동물 울음에 링 모듈레이션과 피치 워블을 섞어 만든 합성 음성입니다.
private final class AlienAlpacaVoice {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0

    init() {
        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        )!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func play() {
        stop()

        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        )!
        let duration = 1.2
        let frameCount = AVAudioFrameCount(sampleRate * duration)

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ), let samples = buffer.floatChannelData?[0] else { return }

        buffer.frameLength = frameCount
        var carrierPhase = 0.0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            let progress = time / duration
            let attack = min(1, time / 0.045)
            let release = min(1, (duration - time) / 0.2)
            let envelope = attack * release

            let chirp = 175 + 105 * sin(.pi * progress)
            let wobble = 22 * sin(2 * .pi * 7.5 * time)
            carrierPhase += 2 * .pi * (chirp + wobble) / sampleRate

            let animalTone = sin(carrierPhase) + 0.42 * sin(carrierPhase * 2.02)
            let alienRing = sin(2 * .pi * 31 * time) * sin(carrierPhase * 1.48)
            let sparkle = sin(2 * .pi * (720 + 170 * sin(2 * .pi * 3.2 * time)) * time)
            let pulse = 0.72 + 0.28 * sin(2 * .pi * 10.5 * time)
            let value = envelope * pulse * (0.43 * animalTone + 0.2 * alienRing + 0.08 * sparkle)

            samples[frame] = Float(max(-0.9, min(0.9, value)))
        }

        do {
            if !engine.isRunning {
                try engine.start()
            }
            player.scheduleBuffer(buffer, at: nil, options: .interrupts)
            player.play()
        } catch {
            // AR 반응은 소리 출력 실패와 관계없이 계속 진행합니다.
        }
    }

    func stop() {
        if player.isPlaying {
            player.stop()
        }
    }
}
