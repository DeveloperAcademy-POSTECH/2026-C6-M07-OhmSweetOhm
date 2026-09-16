import ARKit
import AVFoundation
import PhotosUI
import RealityKit
import Speech
import SwiftUI

struct PetCamView: View {
    @State private var selectedMode: PetCamMode = .ar
    @State private var photoRoomImage: UIImage?

    var body: some View {
        Group {
            switch selectedMode {
            case .ar:
                ARPetCamExperienceView()
            case .photo:
                PhotoPetCamView(roomImage: $photoRoomImage)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("펫캠 방식", selection: $selectedMode) {
                ForEach(PetCamMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.systemImage)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .background(.black)
        .navigationTitle("펫캠")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum PetCamMode: String, CaseIterable, Identifiable {
    case ar
    case photo

    var id: Self { self }

    var title: String {
        switch self {
        case .ar: "AR"
        case .photo: "사진"
        }
    }

    var systemImage: String {
        switch self {
        case .ar: "arkit"
        case .photo: "photo"
        }
    }
}

private struct ARPetCamExperienceView: View {
    @StateObject private var controller = PetCamController()

    var body: some View {
        ZStack {
            PetARView(controller: controller)
                .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 12) {
                instructionCard
                Spacer()
                listeningButton
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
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

                Text(controller.isListening ? "LIVE · 듣는 중" : "펫캠")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(controller.isListening ? .red : .secondary)
            }

            Text("“양파카”라고 불러보세요")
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
        Button {
            controller.toggleListening()
        } label: {
            Label(
                controller.isListening ? "음성 인식 멈추기" : "‘양파카’ 다시 듣기",
                systemImage: controller.isListening ? "mic.fill" : "mic.slash.fill"
            )
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(controller.isListening ? .red : .blue)
        .disabled(controller.isResponding)
    }
}

private struct PhotoPetCamView: View {
    @Binding var roomImage: UIImage?
    @StateObject private var controller = PetCamController(
        requiresCameraPermission: false,
        usesPushToTalk: true
    )
    @StateObject private var scene = PhotoPetSceneController()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var cameraYaw: CGFloat = 0
    @State private var cameraPitch: CGFloat = 0
    @State private var joystickOffset = CGSize.zero
    @State private var joystickVector = CGSize.zero
    @State private var joystickTask: Task<Void, Never>?
    @GestureState private var dragTranslation = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            let effectiveYaw = clamped(
                cameraYaw - dragTranslation.width / max(proxy.size.width * 0.72, 1)
            )
            let effectivePitch = clamped(
                cameraPitch + dragTranslation.height / max(proxy.size.height * 0.45, 1),
                range: -0.55...0.55
            )

            ZStack {
                roomBackground(
                    size: proxy.size,
                    yaw: effectiveYaw,
                    pitch: effectivePitch
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()

                Color.black.opacity(roomImage == nil ? 0.12 : 0.04)

                photoPet(
                    size: proxy.size,
                    yaw: effectiveYaw,
                    pitch: effectivePitch
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(panGesture(size: proxy.size))
            .clipped()
            .overlay(alignment: .top) {
                photoStatusCard
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
            }
            .overlay(alignment: .bottom) {
                photoControls
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
            }
        }
        .background(.black)
        .task {
            controller.attach(sceneCoordinator: scene)
            await controller.start()
            controller.petDidAppear()
        }
        .onDisappear {
            stopJoystick()
            controller.stop()
        }
        .onChange(of: selectedPhoto) { _, newItem in
            guard let newItem else { return }
            Task {
                guard let data = try? await newItem.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                roomImage = image
            }
        }
        .onChange(of: cameraYaw) { _, value in
            scene.cameraYaw = value
        }
    }

    @ViewBuilder
    private func roomBackground(
        size: CGSize,
        yaw: CGFloat,
        pitch: CGFloat
    ) -> some View {
        if let roomImage {
            Image(uiImage: roomImage)
                .resizable()
                .scaledToFill()
                .frame(width: size.width * 2.35, height: size.height * 1.18)
                .offset(
                    x: -yaw * size.width * 0.68,
                    y: pitch * size.height * 0.12
                )
        } else {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.15, blue: 0.21),
                        Color(red: 0.25, green: 0.20, blue: 0.18)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 42, weight: .medium))
                    Text("방 사진을 선택해 주세요")
                        .font(.headline)
                    Text("가로로 넓게 찍은 사진일수록 자연스럽습니다")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                }
                .foregroundStyle(.white)
                .offset(y: -55)
            }
        }
    }

    private func photoPet(
        size: CGSize,
        yaw: CGFloat,
        pitch: CGFloat
    ) -> some View {
        let horizontalPosition = size.width * 0.5
            + (scene.roomPosition - yaw) * size.width * 0.82
        let verticalPosition = size.height * 0.68
            + pitch * size.height * 0.12

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let bounce = scene.isWalking ? sin(time * 15) * 7 : 0
            let sway = scene.isWalking ? sin(time * 7.5) * 2.5 : 0
            let shadowScale = min(scene.proximityScale, 1.65)
            let footPosition = min(
                size.height - 105,
                verticalPosition + 90 * scene.proximityScale
            )

            ZStack {
                Ellipse()
                    .fill(.black.opacity(0.30))
                    .frame(
                        width: 112 * shadowScale,
                        height: 20 * shadowScale
                    )
                    .blur(radius: 5)
                    .position(x: horizontalPosition, y: footPosition)

                PhotoPetModelView()
                    .frame(width: 245, height: 245)
                    .scaleEffect(scene.proximityScale)
                    .rotationEffect(.degrees(sway))
                    .position(x: horizontalPosition, y: verticalPosition + bounce)
                    .shadow(color: .black.opacity(0.32), radius: 12, y: 9)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private var photoStatusCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(controller.isListening ? .red : .secondary)
                    .frame(width: 9, height: 9)

                Text(controller.isListening ? "PHOTO CAM · 듣는 중" : "사진 펫캠")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(controller.isListening ? .red : .secondary)

                Spacer()

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label(
                        roomImage == nil ? "방 사진 선택" : "사진 바꾸기",
                        systemImage: "photo.badge.plus"
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.blue, in: Capsule())
                }
            }

            Text("방을 둘러보다가 “양파카”라고 불러보세요")
                .font(.subheadline.weight(.semibold))

            Text(controller.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if !controller.lastTranscript.isEmpty {
                Text("들은 말: \(controller.lastTranscript)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var photoControls: some View {
        HStack(alignment: .bottom, spacing: 18) {
            cameraJoystick

            Spacer()

            Button {
                controller.toggleListening()
            } label: {
                VStack(spacing: 5) {
                    Image(systemName: controller.isListening ? "waveform" : "mic.fill")
                        .font(.title2.weight(.bold))
                    Text(controller.isListening ? "듣는 중" : "말하기")
                        .font(.caption2.weight(.bold))
                }
                .frame(width: 70, height: 70)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(controller.isListening ? .red : .blue)
            .disabled(controller.isResponding)
        }
    }

    private var cameraJoystick: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.22), lineWidth: 1)
                }

            Circle()
                .fill(.white.opacity(0.18))
                .frame(width: 58, height: 58)
                .overlay {
                    Image(systemName: "move.3d")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .offset(joystickOffset)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        }
        .frame(width: 124, height: 124)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    updateJoystick(translation: value.translation)
                }
                .onEnded { _ in
                    stopJoystick()
                }
        )
        .accessibilityLabel("카메라 조이스틱")
        .accessibilityHint("밀고 있는 방향으로 사진 시점을 움직입니다")
    }

    private func updateJoystick(translation: CGSize) {
        let maximumDistance: CGFloat = 38
        let distance = hypot(translation.width, translation.height)
        let scale = distance > maximumDistance
            ? maximumDistance / max(distance, 1)
            : 1
        let offset = CGSize(
            width: translation.width * scale,
            height: translation.height * scale
        )

        joystickOffset = offset
        joystickVector = CGSize(
            width: offset.width / maximumDistance,
            height: offset.height / maximumDistance
        )

        guard joystickTask == nil else { return }
        joystickTask = Task { @MainActor in
            while !Task.isCancelled {
                cameraYaw = clamped(cameraYaw + joystickVector.width * 0.014)
                cameraPitch = clamped(
                    cameraPitch + joystickVector.height * 0.010,
                    range: -0.55...0.55
                )
                do {
                    try await Task.sleep(for: .milliseconds(16))
                } catch {
                    return
                }
            }
        }
    }

    private func stopJoystick() {
        joystickTask?.cancel()
        joystickTask = nil
        joystickVector = .zero
        withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
            joystickOffset = .zero
        }
    }

    private func panGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                withAnimation(.easeOut(duration: 0.18)) {
                    cameraYaw = clamped(
                        cameraYaw - value.translation.width / max(size.width * 0.72, 1)
                    )
                    cameraPitch = clamped(
                        cameraPitch + value.translation.height / max(size.height * 0.45, 1),
                        range: -0.55...0.55
                    )
                }
            }
    }

    private func clamped(
        _ value: CGFloat,
        range: ClosedRange<CGFloat> = -1...1
    ) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

@MainActor
private final class PhotoPetSceneController: ObservableObject, PetCamSceneCoordinating {
    @Published var roomPosition: CGFloat = -0.62
    @Published var proximityScale: CGFloat = 0.95
    @Published var isWalking = false

    var cameraYaw: CGFloat = 0

    private var approachLevel = 0
    private var movementTask: Task<Void, Never>?
    private let roamingPositions: [CGFloat] = [-0.62, -0.18, 0.48, 0.72, 0.12, -0.44]
    private let proximityScales: [CGFloat] = [1.75, 2.25, 2.85, 3.45]

    var isPetNearCamera: Bool {
        approachLevel > 0
    }

    func startSession() {
        guard approachLevel == 0, movementTask == nil else { return }
        startRoaming()
    }

    func pauseSession() {
        movementTask?.cancel()
        movementTask = nil
        isWalking = false
    }

    func walkPetToCamera(
        onArrival: @escaping @MainActor () -> Void
    ) -> Bool {
        guard approachLevel == 0 else { return false }

        movementTask?.cancel()
        isWalking = true
        withAnimation(.linear(duration: 2.5)) {
            roomPosition = cameraYaw
            proximityScale = proximityScales[0]
        }

        movementTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(2.5))
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.approachLevel = 1
            self.isWalking = false
            self.movementTask = nil
            onArrival()
        }
        return true
    }

    func movePetCloser() {
        guard approachLevel > 0 else { return }
        let nextLevel = min(approachLevel + 1, proximityScales.count)
        guard nextLevel != approachLevel else { return }

        approachLevel = nextLevel
        roomPosition = cameraYaw
        isWalking = true
        withAnimation(.easeInOut(duration: 0.65)) {
            proximityScale = proximityScales[nextLevel - 1]
        }

        movementTask?.cancel()
        movementTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(650))
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.isWalking = false
            self.movementTask = nil
        }
    }

    private func startRoaming() {
        movementTask?.cancel()
        movementTask = Task { @MainActor [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                for position in self.roamingPositions {
                    guard !Task.isCancelled else { return }
                    self.isWalking = true
                    withAnimation(.linear(duration: 2.8)) {
                        self.roomPosition = position
                    }
                    do {
                        try await Task.sleep(for: .seconds(2.8))
                        self.isWalking = false
                        try await Task.sleep(for: .milliseconds(450))
                    } catch {
                        return
                    }
                }
            }
        }
    }
}

private struct PhotoPetModelView: UIViewRepresentable {
    func makeUIView(context: Context) -> ARView {
        let view = ARView(
            frame: .zero,
            cameraMode: .nonAR,
            automaticallyConfigureSession: false
        )
        view.isOpaque = false
        view.backgroundColor = .clear
        view.environment.background = .color(.clear)

        do {
            let pet = try Entity.load(named: "Sheep")
            normalize(pet)

            let anchor = AnchorEntity(world: SIMD3<Float>(0, -0.48, -1.15))
            anchor.addChild(pet)

            let light = DirectionalLight()
            light.light.intensity = 1_800
            light.orientation = simd_quatf(
                angle: -.pi / 4,
                axis: SIMD3<Float>(1, 0, 0)
            )
            anchor.addChild(light)
            view.scene.addAnchor(anchor)
        } catch {
            // 사진 모드의 나머지 기능은 모델 로딩 실패와 관계없이 사용할 수 있습니다.
        }

        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    private func normalize(_ entity: Entity) {
        let bounds = entity.visualBounds(relativeTo: entity)
        let longestSide = max(
            bounds.extents.x,
            max(bounds.extents.y, bounds.extents.z)
        )
        guard longestSide > 0 else { return }

        let uniformScale: Float = 0.9 / longestSide
        entity.scale = SIMD3<Float>(repeating: uniformScale)
        entity.position.x -= bounds.center.x * uniformScale
        entity.position.y -= bounds.min.y * uniformScale + 0.035
        entity.position.z -= bounds.center.z * uniformScale
    }
}

@MainActor
private protocol PetCamSceneCoordinating: AnyObject {
    var isPetNearCamera: Bool { get }

    func startSession()
    func pauseSession()
    func walkPetToCamera(
        onArrival: @escaping @MainActor () -> Void
    ) -> Bool
    func movePetCloser()
}

@MainActor
private final class PetCamController: ObservableObject {
    @Published var statusMessage = "카메라를 준비하고 있어요"
    @Published var lastTranscript = ""
    @Published var isListening = false
    @Published var isResponding = false

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let speechAudioEngine = AVAudioEngine()
    private let petVoice = AlienAlpacaVoice()

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var hasInputTap = false
    private var isActive = false
    private var restartTask: Task<Void, Never>?
    private var lastWakeTime = Date.distantPast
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
        stopListening(deactivateSession: true)
        petVoice.stop()
        sceneCoordinator?.pauseSession()
    }

    func toggleListening() {
        if isListening {
            stopListening(deactivateSession: true)
            statusMessage = "음성 인식을 멈췄어요"
        } else {
            isActive = true
            lastTranscript = ""
            startListening()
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
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private func startListening() {
        guard isActive, !isResponding, !speechAudioEngine.isRunning else { return }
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
            request.contextualStrings = ["양파카"]
            recognitionRequest = request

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
                    guard let self else { return }

                    if let result {
                        let transcript = result.bestTranscription.formattedString
                        self.lastTranscript = transcript
                        self.process(transcript: transcript)
                    }

                    if error != nil || result?.isFinal == true {
                        self.scheduleRecognitionRestart()
                    }
                }
            }

            speechAudioEngine.prepare()
            try speechAudioEngine.start()
            isListening = true
            statusMessage = "듣고 있어요. 양파카를 불러보세요"
        } catch {
            tearDownRecognition()
            statusMessage = "음성 인식을 시작하지 못했어요"
        }
    }

    private func process(transcript: String) {
        let normalized = transcript.filter { !$0.isWhitespace && !$0.isPunctuation }
        guard normalized.contains("양파카") else { return }
        guard Date().timeIntervalSince(lastWakeTime) > 1.2 else { return }

        lastWakeTime = Date()
        respondToName()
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
            if let status {
                self.statusMessage = status
            }
            if self.usesPushToTalk {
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
        if speechAudioEngine.isRunning {
            speechAudioEngine.stop()
        }

        if hasInputTap {
            speechAudioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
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
        private var anchorMovement: AnimationPlaybackController?
        private var roamingCenter: SIMD3<Float>?
        private var currentPetPosition = SIMD3<Float>.zero
        private var floorHeight: Float = 0
        private var approachLevel = 0
        private var placementFrameCount = 0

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
            movementTask?.cancel()
            movementTask = nil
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
