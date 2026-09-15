import SwiftUI
import RealityKit
import Combine
import Speech
import AVFoundation

// =====================================================================
// 훈련 화면
//
// 사양: 프로젝트 문서 "훈련-화면-구현-사양.md"
// 방침: 파일을 추가하면 project.pbxproj 충돌이 나므로 이 한 파일에 전부 넣는다.
//
// 훈련 3종
//   손            양파카의 앞발을 직접 터치
//   이름 부르면 오기  음성 인식 — "양파카"를 알아듣는다 (실제 구현)
//   윙크           버튼
//
// 성공 판정은 시도 횟수에 따라 확률이 오른다 (20% → 40% → 60%).
// 실패하면 갸우뚱한다. 무반응은 고장처럼 보이고, 갸우뚱은 오해처럼 보인다.
// =====================================================================


// MARK: - 훈련 항목

enum TrainingAction: Int, CaseIterable, Identifiable {
    case paw = 1
    case comeWhenCalled
    case wink
    case wait
    case spin
    case lieDown
    case highFive
    case followWalk
    case greet
    case playDead

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .paw:            return "손"
        case .comeWhenCalled: return "이름 부르면 오기"
        case .wink:           return "윙크"
        case .wait:           return "기다려"
        case .spin:           return "빙글 돌기"
        case .lieDown:        return "엎드려"
        case .highFive:       return "하이파이브"
        case .followWalk:     return "따라 걷기"
        case .greet:          return "인사하기"
        case .playDead:       return "자는 척하기"
        }
    }

    /// 1~3번만 훈련 가능. 4번 이하는 회색 텍스트만 — 자물쇠·조건 표시를 붙이지 않는다.
    var isTrainable: Bool { rawValue <= 3 }

    var guideText: String {
        switch self {
        case .paw:            return "양파카의 앞발을 만져보세요"
        case .comeWhenCalled: return "양파카의 이름을 불러보세요"
        case .wink:           return "양파카를 보면서 한쪽 눈을 감아보세요"
        default:              return ""
        }
    }

    /// 훈련 중 화면에서 어떻게 시도를 받을지
    var inputMode: TrainingInput {
        switch self {
        case .paw:            return .touchPaw
        case .comeWhenCalled: return .voice
        default:              return .button
        }
    }

    static var trainable: [TrainingAction] { allCases.filter(\.isTrainable) }
}

enum TrainingInput {
    case touchPaw   // 양파카의 앞발을 터치
    case voice      // "양파카" 음성 인식
    case button     // 버튼
}


// MARK: - 기록

/// 누적 지표만 쌓는다. "마지막 훈련 3일 전" 같은 최근성은 넣지 않는다 —
/// 공백이 곧 방치 신호가 되어 "미안함이 들지 않는가"(검증 질문 ④)를 깎는다.
struct TrainingProgress: Codable {
    var attemptCount: Int = 0
    var successCount: Int = 0
    var trainedSeconds: Int = 0
    var learnedInApp: Bool = false

    var hasRecord: Bool { attemptCount > 0 }
}

final class TrainingStore: ObservableObject {
    @Published private(set) var progress: [Int: TrainingProgress] = [:]

    private let storageKey = "training.progress.v1"

    init() { restore() }

    func record(for action: TrainingAction) -> TrainingProgress {
        progress[action.rawValue] ?? TrainingProgress()
    }

    /// 시도할 때마다 바로 기록한다.
    /// 세션이 끝날 때 한꺼번에 저장하면 앱을 내리거나 중간에 빠져나갈 때 통째로 날아간다.
    func addAttempt(_ action: TrainingAction, succeeded: Bool) {
        var p = record(for: action)
        p.attemptCount += 1
        if succeeded {
            p.successCount += 1
            p.learnedInApp = true
        }
        progress[action.rawValue] = p
        persist()
    }

    /// 훈련 중 1초마다 누적한다. 저장은 10초에 한 번만 해서 과하게 쓰지 않는다.
    func addSecond(_ action: TrainingAction) {
        var p = record(for: action)
        p.trainedSeconds += 1
        progress[action.rawValue] = p
        if p.trainedSeconds % 10 == 0 { persist() }
    }

    func flush() { persist() }

    func clear() {
        progress = [:]
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Int: TrainingProgress].self, from: data)
        else { return }
        progress = decoded
    }
}


// MARK: - 성공 확률

/// 팀 합의는 "반복 횟수와 친밀도에 영향받는 확률적 학습"이다.
/// 친밀도가 쌓일 시간이 없는 PoC에서는 시도 횟수만으로 확률을 올린다.
/// 고정 확률로 두면 대부분 두 번 안에 성공해서 실패 문구 3단계가 보이지 않는다.
enum SuccessChance {
    static func probability(forAttempt n: Int) -> Double {
        switch n {
        case ...2:  return 0.2
        case 3...4: return 0.4
        default:    return 0.6
        }
    }

    /// 숫자 없이 진전을 전달한다
    static func failureText(forAttempt n: Int) -> String {
        switch n {
        case ...2:  return "아직 무슨 말인지 모르는 것 같아요"
        case 3...4: return "알아들은 것 같은데 망설이고 있어요"
        default:    return "거의 다 됐어요"
        }
    }
}


// MARK: - 음성 인식 — "양파카"

/// 이름 부르기만 실제로 구현한다. 인식 정확도보다 반응 지연을 짧게 잡는다.
/// 애착은 정확도가 아니라 즉각성에서 온다.
final class NameListener: ObservableObject {

    enum State: Equatable {
        case idle
        case listening
        case denied
        case unavailable(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var heardText: String = ""

    /// "양파카"로 들릴 수 있는 표기들
    private let keywords = ["양파카", "양파까", "양파가", "얌파카", "양빠카", "양파 카"]

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko_KR"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onHeard: (() -> Void)?
    private var lastFiredAt = Date.distantPast

    func start(onHeard: @escaping () -> Void) {
        self.onHeard = onHeard

        guard Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else {
            state = .unavailable("마이크·음성 인식 권한 설명이 프로젝트에 없습니다")
            return
        }

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self else { return }
                guard status == .authorized else { self.state = .denied; return }
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else { self.state = .denied; return }
                        self.beginSession()
                    }
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = .idle
    }

    private func beginSession() {
        guard let recognizer, recognizer.isAvailable else {
            state = .unavailable("한국어 음성 인식을 쓸 수 없습니다")
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true   // 즉각성을 위해 중간 결과도 받는다
            self.request = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    DispatchQueue.main.async { self.heardText = text }
                    if self.matches(text) { self.fire() }
                }
                if error != nil { DispatchQueue.main.async { self.state = .idle } }
            }

            state = .listening
        } catch {
            state = .unavailable("마이크를 열지 못했습니다")
        }
    }

    private func matches(_ text: String) -> Bool {
        let cleaned = text.replacingOccurrences(of: " ", with: "")
        return keywords.contains { cleaned.contains($0.replacingOccurrences(of: " ", with: "")) }
    }

    /// 한 번 부른 걸 여러 번으로 세지 않도록 잠근다
    private func fire() {
        guard Date().timeIntervalSince(lastFiredAt) > 1.5 else { return }
        lastFiredAt = Date()
        DispatchQueue.main.async { [weak self] in
            self?.heardText = ""
            self?.onHeard?()
        }
    }
}


// MARK: - 양파카 (RealityKit)

/// Sheep.usdz는 뼈대·애니메이션이 없는 정지 메시다.
/// 부위별 엔티티(Arm_R, Ear_L/R, Eye ...)가 분리되어 있어 엔티티 단위로 움직인다.
///
/// RealityView(iOS 18) 대신 ARView(.nonAR)를 쓴다. iOS 17을 유지하면서
/// usdz의 축 정보를 RealityKit이 알아서 처리해주는 이점만 가져온다.
///
/// 노드를 역할별로 나눈 이유
///   root      다가오기(이동)
///    └ tilt    갸우뚱(회전)
///       └ breath 호흡(스케일)
///          └ model
/// 한 엔티티에 여러 동작을 걸면 서로 덮어써서 자세가 어긋난 채 남는다.
/// 각 동작은 자기 노드만 건드리고, 끝나면 항상 기준 자세(identity)로 되돌아간다.
final class PetController: ObservableObject {

    enum State: Equatable {
        case loading, ready, failed(String)
    }

    @Published private(set) var state: State = .loading

    let root = Entity()
    private let tilt = Entity()
    private let breath = Entity()

    private var model: Entity?
    private var pawPivot: Entity?      // 앞발 회전 중심
    private var pawEntity: Entity?     // 앞발 본체 (터치 반응용)
    private var ears: [Entity] = []
    private var winkTarget: Entity?

    /// 되돌아갈 기준 자세. 현재 자세를 읽어 쓰면 오차가 쌓여 조금씩 어긋난다.
    private var restTransforms: [ObjectIdentifier: Transform] = [:]

    private var breathTimer: Timer?
    private var cancellable: AnyCancellable?

    private let canonicalHeight: Float = 1.0

    init() {
        root.addChild(tilt)
        tilt.addChild(breath)
        load()
    }

    deinit { breathTimer?.invalidate() }

    // MARK: 로딩

    private func load() {
        guard let url = Bundle.main.url(forResource: "Sheep", withExtension: "usdz") else {
            state = .failed("Sheep.usdz를 찾지 못했습니다")
            return
        }
        cancellable = Entity.loadAsync(contentsOf: url)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure = completion {
                    self?.state = .failed("Sheep.usdz를 불러오지 못했습니다")
                }
            } receiveValue: { [weak self] entity in
                guard let self else { return }
                self.install(entity)
                self.state = .ready
            }
    }

    private func install(_ entity: Entity) {
        let bounds = entity.visualBounds(relativeTo: entity)
        let height = max(bounds.extents.y, .ulpOfOne)
        let scale = canonicalHeight / height
        entity.scale = SIMD3<Float>(repeating: scale)
        entity.position = SIMD3<Float>(-bounds.center.x * scale,
                                       -bounds.min.y * scale,
                                       -bounds.center.z * scale)
        breath.addChild(entity)
        model = entity

        installPawPivot()

        ears = []
        findAll("ear", into: &ears)

        var eyes: [Entity] = []
        findAll("lid", into: &eyes)
        if eyes.isEmpty { findAll("eye", into: &eyes) }
        winkTarget = eyes.first

        // 기준 자세를 한 번만 기록해둔다
        remember(root); remember(tilt); remember(breath); remember(entity)
        if let pawPivot { remember(pawPivot) }
        if let pawEntity { remember(pawEntity) }
        ears.forEach { remember($0) }
        if let winkTarget { remember(winkTarget) }
    }

    private func remember(_ entity: Entity) {
        restTransforms[ObjectIdentifier(entity)] = entity.transform
    }

    private func rest(of entity: Entity) -> Transform {
        restTransforms[ObjectIdentifier(entity)] ?? .identity
    }

    private func restore(_ entity: Entity, duration: TimeInterval) {
        entity.move(to: rest(of: entity), relativeTo: entity.parent,
                    duration: duration, timingFunction: .easeInOut)
    }

    /// 어떤 이유로든 자세가 어긋났을 때 즉시 되돌린다. 화면이 열릴 때마다 호출한다.
    func resetPose() {
        for entity in [root, tilt, breath] { entity.transform = rest(of: entity) }
        if let model { model.transform = rest(of: model) }
        if let pawPivot { pawPivot.transform = rest(of: pawPivot) }
        if let pawEntity { pawEntity.transform = rest(of: pawEntity) }
        ears.forEach { $0.transform = rest(of: $0) }
        if let winkTarget { winkTarget.transform = rest(of: winkTarget) }
    }

    // MARK: 부위 찾기

    private func find(_ key: String, in entity: Entity? = nil) -> Entity? {
        guard let start = entity ?? model else { return nil }
        if start.name.lowercased().contains(key.lowercased()) { return start }
        for child in start.children {
            if let found = find(key, in: child) { return found }
        }
        return nil
    }

    private func findAll(_ key: String, in entity: Entity? = nil, into result: inout [Entity]) {
        guard let start = entity ?? model else { return }
        if start.name.lowercased().contains(key.lowercased()) { result.append(start) }
        for child in start.children { findAll(key, in: child, into: &result) }
    }

    func enablePawTouch() {
        var arms: [Entity] = []
        findAll("arm", into: &arms)
        arms.forEach { $0.generateCollisionShapes(recursive: true) }
    }

    func isPaw(_ entity: Entity) -> Bool {
        var current: Entity? = entity
        while let e = current {
            if e.name.lowercased().contains("arm") { return true }
            current = e.parent
        }
        return false
    }

    /// 모델에 뼈대가 없어 앞발의 회전 중심이 어깨에 없다.
    /// 앞발을 빈 엔티티 아래로 옮겨 붙이고 그 엔티티를 앞발 윗끝에 두어 회전 중심을 만든다.
    private func installPawPivot() {
        guard let arm = find("arm_r") ?? find("arm"),
              let parent = arm.parent else { return }

        let bounds = arm.visualBounds(relativeTo: parent)
        let shoulder = SIMD3<Float>(bounds.center.x, bounds.max.y, bounds.center.z)

        let pivot = Entity()
        pivot.name = "PawPivot"
        pivot.position = shoulder
        parent.addChild(pivot)

        let offset = arm.position - shoulder
        arm.removeFromParent()
        arm.position = offset
        pivot.addChild(arm)

        pawPivot = pivot
        pawEntity = arm
    }

    // MARK: 동작

    /// 대기 — 숨 쉬듯 미세하게. "지금 나를 보고 있다"의 최소 조건.
    func startBreathing() {
        breathTimer?.invalidate()
        var inhale = true
        let base = rest(of: breath)
        breathTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { [weak self] _ in
            guard let self, self.state == .ready else { return }
            var target = base
            if inhale { target.scale = base.scale * 1.018 }
            self.breath.move(to: target, relativeTo: self.breath.parent,
                             duration: 1.4, timingFunction: .easeInOut)
            inhale.toggle()
        }
        breathTimer?.fire()
    }

    func stopBreathing() {
        breathTimer?.invalidate()
        breathTimer = nil
        restore(breath, duration: 0.3)
    }

    /// 터치했다는 걸 알려준다 — 크기 반응 + 햅틱
    func playTouchFeedback() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard let paw = pawEntity else { return }
        let base = rest(of: paw)
        var popped = base
        popped.scale = base.scale * 1.18
        paw.move(to: popped, relativeTo: paw.parent, duration: 0.09, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self else { return }
            self.restore(paw, duration: 0.14)
        }
    }

    /// 실패 — 갸우뚱. 무반응은 고장처럼 보이고, 갸우뚱은 오해처럼 보인다.
    /// 기준 자세로 되돌아가므로 여러 번 반복해도 기울기가 쌓이지 않는다.
    func playTilt() {
        let base = rest(of: tilt)
        var tilted = base
        tilted.rotation = simd_quatf(angle: 0.24, axis: SIMD3<Float>(0, 0, 1)) * base.rotation
        tilt.move(to: tilted, relativeTo: tilt.parent, duration: 0.28, timingFunction: .easeOut)

        for ear in ears {
            let earBase = rest(of: ear)
            var up = earBase
            up.rotation = simd_quatf(angle: 0.3, axis: SIMD3<Float>(1, 0, 0)) * earBase.rotation
            ear.move(to: up, relativeTo: ear.parent, duration: 0.28, timingFunction: .easeOut)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.restore(self.tilt, duration: 0.38)
            self.ears.forEach { self.restore($0, duration: 0.38) }
        }
    }

    /// 손 — 앞발을 확실히 보이도록 높이 든다
    func playPaw() {
        guard let pivot = pawPivot else { return }
        let base = rest(of: pivot)
        var raised = base
        raised.rotation = simd_quatf(angle: -1.7, axis: SIMD3<Float>(1, 0, 0)) * base.rotation
        pivot.move(to: raised, relativeTo: pivot.parent, duration: 0.4, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            guard let self else { return }
            self.restore(pivot, duration: 0.4)
        }
    }

    /// 이름 부르기 — 나에게 다가온다. 관절이 필요 없는 유일하게 확실한 동작.
    func playApproach() {
        let base = rest(of: root)
        var near = base
        near.translation.z += 0.55
        near.scale = base.scale * 1.12
        root.move(to: near, relativeTo: root.parent, duration: 0.7, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self else { return }
            self.restore(self.root, duration: 0.6)
        }
    }

    /// 윙크 — 눈꺼풀이 따로 있으면 그것을, 없으면 눈을 감는다
    func playWink() {
        guard let target = winkTarget else { return }
        let base = rest(of: target)
        var closed = base
        closed.scale.y = base.scale.y * 0.05
        target.move(to: closed, relativeTo: target.parent, duration: 0.18, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            self.restore(target, duration: 0.2)
        }
    }

    func playSuccess(_ action: TrainingAction) {
        switch action {
        case .paw:            playPaw()
        case .comeWhenCalled: playApproach()
        case .wink:           playWink()
        default:              break
        }
    }
}


// MARK: - 양파카 표시

private struct PetStageView: UIViewRepresentable {
    let controller: PetController
    var onPawTap: (() -> Void)?

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero,
                          cameraMode: .nonAR,
                          automaticallyConfigureSession: false)
        view.environment.background = .color(.clear)
        view.backgroundColor = .clear

        let anchor = AnchorEntity(world: .zero)
        view.scene.addAnchor(anchor)
        anchor.addChild(controller.root)

        // 빈스의 "주인 반겨주기"와 같은 눈높이로 잡는다
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 35
        camera.look(at: SIMD3<Float>(0, 0.45, 0),
                    from: SIMD3<Float>(0, 0.6, 2.6),
                    relativeTo: nil)
        anchor.addChild(camera)

        let key = DirectionalLight()
        key.light.intensity = 3200
        key.light.color = .white
        key.look(at: .zero, from: SIMD3<Float>(1.2, 2.2, 2.0), relativeTo: nil)
        anchor.addChild(key)

        let fill = DirectionalLight()
        fill.light.intensity = 1400
        fill.look(at: .zero, from: SIMD3<Float>(-1.6, 1.0, 1.4), relativeTo: nil)
        anchor.addChild(fill)

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.onPawTap = onPawTap
        context.coordinator.controller = controller
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller, onPawTap: onPawTap)
    }

    final class Coordinator: NSObject {
        var controller: PetController
        var onPawTap: (() -> Void)?
        weak var view: ARView?

        init(controller: PetController, onPawTap: (() -> Void)?) {
            self.controller = controller
            self.onPawTap = onPawTap
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view, let onPawTap else { return }
            let point = gesture.location(in: view)
            guard let hit = view.entity(at: point) else { return }
            if controller.isPaw(hit) { onPawTap() }
        }
    }
}


// MARK: - 배경

/// 훈련 화면 배경을 흰색과 실제 공간 사진 사이에서 바꾼다.
/// "내 공간에 양파카가 있다"를 AR 없이 건드려보기 위한 최소 장치.
final class BackgroundStore: ObservableObject {
    @Published var photo: UIImage?
    @Published var usesPhoto: Bool = false

    var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }
}


/// 후면 카메라로 한 장 찍는다
private struct CameraPicker: UIViewControllerRepresentable {
    var onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        if UIImagePickerController.isCameraDeviceAvailable(.rear) {
            picker.cameraDevice = .rear
        }
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onFinish: { dismiss() })
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (UIImage) -> Void
        let onFinish: () -> Void

        init(onCapture: @escaping (UIImage) -> Void, onFinish: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onFinish = onFinish
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onCapture(image) }
            onFinish()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish()
        }
    }
}


/// 흰 배경 또는 찍어둔 사진
///
/// scaledToFill()만 쓰면 사진이 컨테이너 밖으로 넘치면서 레이아웃 전체가
/// 화면보다 넓어진다. 그러면 위아래 버튼의 좌우 여백이 화면 밖으로 밀려
/// 꽉 찬 막대처럼 보인다. GeometryReader로 크기를 고정하고 잘라낸다.
private struct TrainingBackground: View {
    @ObservedObject var background: BackgroundStore

    var body: some View {
        GeometryReader { geo in
            if background.usesPhoto, let photo = background.photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.white.opacity(0.12))   // 양파카와 글자가 묻히지 않게
            } else {
                Color.white
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .ignoresSafeArea()
    }
}


// MARK: - 진입점

enum TrainingPhase: Equatable {
    case dictionary
    case guidance(TrainingAction)
    case session(TrainingAction)
    case success(TrainingAction, attempts: Int)
}

struct TrainingView: View {
    @StateObject private var store = TrainingStore()
    @StateObject private var pet = PetController()
    @StateObject private var background = BackgroundStore()
    @State private var phase: TrainingPhase = .dictionary

    var body: some View {
        content
            .environmentObject(store)
            .environmentObject(background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(phase == .dictionary ? .large : .inline)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .dictionary:
            DictionaryScreen { phase = .guidance($0) }

        case .guidance(let action):
            GuidanceScreen(action: action,
                           onStart: { phase = .session(action) },
                           onBack: { phase = .dictionary })

        case .session(let action):
            SessionScreen(action: action, pet: pet) { attempts in
                phase = .success(action, attempts: attempts)
            } onQuit: {
                phase = .dictionary
            }

        case .success(let action, let attempts):
            SuccessScreen(action: action, attempts: attempts, pet: pet,
                          onDictionary: { phase = .dictionary },
                          onRetry: { phase = .session(action) })
        }
    }

    private var title: String {
        switch phase {
        case .dictionary:         return "훈련 사전"
        case .guidance(let a):    return a.title
        case .session(let a):     return a.title
        case .success(let a, _):  return a.title
        }
    }
}


// MARK: - 훈련 사전

private struct DictionaryScreen: View {
    @EnvironmentObject private var store: TrainingStore
    var onSelect: (TrainingAction) -> Void

    @State private var showsResetConfirm = false

    private let columns = [GridItem(.flexible(), spacing: 12),
                           GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(TrainingAction.allCases) { action in
                    if action.isTrainable {
                        Button { onSelect(action) } label: { cell(action) }
                            .buttonStyle(.plain)
                    } else {
                        cell(action)   // 4번 이하는 탭 불가
                    }
                }
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("초기화") { showsResetConfirm = true }
                    .tint(.secondary)
            }
        }
        .confirmationDialog("기록을 모두 지울까요?",
                            isPresented: $showsResetConfirm,
                            titleVisibility: .visible) {
            Button("모두 지우기", role: .destructive) { store.clear() }
            Button("취소", role: .cancel) {}
        } message: {
            Text("시도 횟수와 함께한 시간이 모두 사라집니다.")
        }
    }

    private func cell(_ action: TrainingAction) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(action.title)
                .font(.headline)
                .foregroundStyle(action.isTrainable ? Color.primary : Color.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let line = recordLine(action) {
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.08), lineWidth: 1) }
    }

    /// 분모를 붙이지 않는다. 시작 날짜도 넣지 않는다.
    private func recordLine(_ action: TrainingAction) -> String? {
        guard action.isTrainable else { return nil }
        let p = store.record(for: action)
        guard p.hasRecord else { return "아직 해본 적 없어요" }
        // attemptCount는 실패와 성공을 모두 합한 실제 시도 횟수다
        return "\(p.attemptCount)번 · \(TimeText.short(p.trainedSeconds)) 함께함"
    }
}


enum TimeText {
    /// 45초 / 23분 / 1시간 5분
    static func short(_ seconds: Int) -> String {
        if seconds < 60 { return "\(max(0, seconds))초" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)분" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h)시간" : "\(h)시간 \(m)분"
    }
}


// MARK: - 가이드

private struct GuidanceScreen: View {
    let action: TrainingAction
    var onStart: () -> Void
    var onBack: () -> Void

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            VStack(spacing: 40) {
                Spacer()
                Text(action.guideText)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Spacer()
                Button(action: onStart) {
                    Text("시작하기")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 24)
                Button("사전으로", action: onBack)
                    .font(.subheadline).tint(.secondary)
                    .padding(.bottom, 20)
            }
        }
    }
}


// MARK: - 훈련 중

private struct SessionScreen: View {
    let action: TrainingAction
    @ObservedObject var pet: PetController
    var onSuccess: (Int) -> Void
    var onQuit: () -> Void

    @EnvironmentObject private var store: TrainingStore
    @EnvironmentObject private var background: BackgroundStore
    @StateObject private var listener = NameListener()
    @State private var showsCamera = false

    @State private var attempts = 0
    @State private var successes = 0
    @State private var isJudging = false
    @State private var message: String?
    @State private var startedAt = Date()

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            TrainingBackground(background: background)

            VStack(spacing: 0) {
                statusBar
                Spacer(minLength: 0)
                stage
                Spacer(minLength: 0)
                messageArea
                inputArea
            }
            .padding(.bottom, 24)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("사전으로") { quit() }.tint(.secondary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if background.usesPhoto {
                        background.usesPhoto = false          // 흰 배경으로
                    } else if background.cameraAvailable {
                        showsCamera = true                    // 지금 보이는 공간을 찍는다
                    }
                } label: {
                    Image(systemName: background.usesPhoto ? "photo.fill" : "photo")
                }
                .tint(.black)
                .disabled(!background.usesPhoto && !background.cameraAvailable)
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { image in
                background.photo = image
                background.usesPhoto = true
            }
            .ignoresSafeArea()
        }
        .onReceive(ticker) { _ in store.addSecond(action) }
        .onAppear {
            startedAt = Date()
            pet.resetPose()
            pet.enablePawTouch()
            pet.startBreathing()
            if action.inputMode == .voice {
                listener.start { attemptTraining() }
            }
        }
        .onDisappear {
            listener.stop()
            store.flush()
            pet.stopBreathing()
            pet.resetPose()
        }
    }

    // MARK: 상단 — 시도 · 성공 · 함께한 시간

    private var statusBar: some View {
        let saved = store.record(for: action)
        return HStack(spacing: 20) {
            stat("시도", "\(attempts)")
            stat("성공", "\(successes)")
            stat("함께한 시간", TimeText.short(saved.trainedSeconds))
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.headline.monospacedDigit())
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 양파카

    @ViewBuilder
    private var stage: some View {
        Group {
            switch pet.state {
            case .loading:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("양파카를 부르는 중").font(.caption).foregroundStyle(.secondary)
                }
            case .failed(let reason):
                Text(reason).font(.footnote).foregroundStyle(.secondary)
            case .ready:
                PetStageView(controller: pet) {
                    guard action.inputMode == .touchPaw else { return }
                    pet.playTouchFeedback()   // 눌렸다는 걸 먼저 알린다
                    attemptTraining()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 420)
    }

    private var messageArea: some View {
        Text(message ?? " ")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(height: 24)
            .animation(.easeInOut(duration: 0.2), value: message)
    }

    // MARK: 입력

    @ViewBuilder
    private var inputArea: some View {
        switch action.inputMode {
        case .touchPaw:
            Text("양파카의 앞발을 만져보세요")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.vertical, 18)

        case .voice:
            VStack(spacing: 8) {
                switch listener.state {
                case .listening:
                    Label("듣고 있어요", systemImage: "waveform")
                        .font(.footnote).foregroundStyle(.secondary)
                case .denied:
                    Text("설정에서 마이크와 음성 인식을 허용해주세요")
                        .font(.caption).foregroundStyle(.secondary)
                case .unavailable(let reason):
                    Text(reason).font(.caption).foregroundStyle(.secondary)
                case .idle:
                    Text("준비 중").font(.caption).foregroundStyle(.secondary)
                }
                if !listener.heardText.isEmpty {
                    Text(listener.heardText)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 14)

        case .button:
            Button { attemptTraining() } label: {
                Text("훈련하기")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(isJudging ? Color.gray : Color.black,
                                in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(isJudging)
            .padding(.horizontal, 24)
        }
    }

    // MARK: 판정

    private func attemptTraining() {
        guard !isJudging else { return }
        isJudging = true
        attempts += 1
        message = nil

        let n = attempts
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let succeeded = Double.random(in: 0...1) < SuccessChance.probability(forAttempt: n)
            store.addAttempt(action, succeeded: succeeded)   // 실패도 기록한다

            if succeeded {
                successes += 1
                pet.playSuccess(action)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                listener.stop()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { onSuccess(n) }
            } else {
                pet.playTilt()
                message = SuccessChance.failureText(forAttempt: n)
                isJudging = false
            }
        }
    }

    private func quit() {
        listener.stop()
        store.flush()
        onQuit()
    }
}


// MARK: - 성공

private struct SuccessScreen: View {
    let action: TrainingAction
    let attempts: Int
    @ObservedObject var pet: PetController
    var onDictionary: () -> Void
    var onRetry: () -> Void

    @EnvironmentObject private var background: BackgroundStore

    var body: some View {
        ZStack {
            TrainingBackground(background: background)
            VStack(spacing: 0) {
                Text("\(action.title) 성공!")
                    .font(.largeTitle.weight(.bold))
                    .padding(.top, 8)

                Spacer(minLength: 0)
                PetStageView(controller: pet).frame(height: 340)

                // 종결이 아니라 미완결. 훈련의 목적지를 앱 바깥으로 옮긴다.
                VStack(spacing: 6) {
                    Text("앱에서는 할 수 있게 됐어요")
                    Text("직접 만나서도 할 수 있는지 볼까요?")
                }
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding(.top, 20)

                Text("\(attempts)번 만에 됐어요")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.top, 12)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    Button(action: onDictionary) {
                        Text("사전으로")
                            .font(.headline).foregroundStyle(.black)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Color.black.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 14))
                    }
                    Button(action: onRetry) {
                        Text("한 번 더")
                            .font(.headline).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(.black, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear {
            pet.resetPose()
            pet.startBreathing()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                pet.playSuccess(action)
            }
        }
        .onDisappear {
            pet.stopBreathing()
            pet.resetPose()
        }
    }
}


#Preview {
    NavigationStack { TrainingView() }
}
