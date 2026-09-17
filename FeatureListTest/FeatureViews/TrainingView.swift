import SwiftUI
import RealityKit
import Combine
import Speech
import AVFoundation
import ARKit
import Vision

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
        case .paw:            return "양파카에게 ‘손’ 동작을 훈련시켜보세요"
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


// MARK: - 손 모양 인식
//
// 실제 손을 카메라로 본다. 필요한 구분은 세 가지뿐이다.
//   없음 / 편 손 / 주먹
// 주먹을 쥐면 간식을 손에 쥔 것으로, 편 손은 간식을 내미는 것으로 읽는다.

enum HandShape: Equatable {
    case none, open, fist
}

final class HandTracker: NSObject, ObservableObject {
    @Published private(set) var shape: HandShape = .none
    /// 손바닥 위치 (화면 비율 0~1, 좌상단 기준). 쥐고 있는 간식을 손 위에 그리기 위해 쓴다.
    @Published private(set) var palm: CGPoint?

    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 1
        return r
    }()

    private var frameSkip = 0
    private var recent: [HandShape] = []
    private let queue = DispatchQueue(label: "hand.pose")
    private var busy = false

    /// ARSession이 주는 프레임에서 손을 찾는다. 매 프레임 돌리면 무거워 5프레임에 한 번만.
    func process(_ pixelBuffer: CVPixelBuffer) {
        frameSkip += 1
        guard frameSkip % 5 == 0, !busy else { return }
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            defer { self.busy = false }
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
            do {
                try handler.perform([self.request])
                let ob = self.request.results?.first
                let found = self.classify(ob)
                let point = self.palmPoint(ob)
                DispatchQueue.main.async {
                    self.settle(found)
                    self.palm = point
                }
            } catch {
                DispatchQueue.main.async { self.settle(.none); self.palm = nil }
            }
        }
    }

    /// 한 프레임만 보고 바꾸면 덜덜 떨린다. 최근 3프레임이 같을 때만 상태를 바꾼다.
    private func settle(_ s: HandShape) {
        recent.append(s)
        if recent.count > 3 { recent.removeFirst() }
        if recent.count == 3, recent.allSatisfy({ $0 == s }), shape != s {
            shape = s
        }
    }

    /// 손목에서 손끝까지의 거리가 손목에서 손가락 밑동까지보다 짧으면 굽은 것으로 본다.
    private func classify(_ observation: VNHumanHandPoseObservation?) -> HandShape {
        guard let ob = observation, let all = try? ob.recognizedPoints(.all) else { return .none }
        guard let wrist = all[.wrist], wrist.confidence > 0.3 else { return .none }

        let fingers: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] = [
            (.indexTip, .indexMCP), (.middleTip, .middleMCP),
            (.ringTip, .ringMCP), (.littleTip, .littleMCP)
        ]

        var curled = 0, extended = 0
        for (tipName, mpName) in fingers {
            guard let tip = all[tipName], let mp = all[mpName],
                  tip.confidence > 0.25, mp.confidence > 0.25 else { continue }
            let dTip = hypot(tip.location.x - wrist.location.x, tip.location.y - wrist.location.y)
            let dMP = hypot(mp.location.x - wrist.location.x, mp.location.y - wrist.location.y)
            if dTip < dMP * 1.15 { curled += 1 } else if dTip > dMP * 1.5 { extended += 1 }
        }

        if curled >= 3 { return .fist }
        if extended >= 3 { return .open }
        return .none
    }

    /// 손바닥 한가운데 — 중지 밑동과 손목의 중간
    private func palmPoint(_ ob: VNHumanHandPoseObservation?) -> CGPoint? {
        guard let ob, let all = try? ob.recognizedPoints(.all),
              let wrist = all[.wrist], let mid = all[.middleMCP],
              wrist.confidence > 0.3, mid.confidence > 0.25 else { return nil }
        let x = (wrist.location.x + mid.location.x) / 2
        let y = (wrist.location.y + mid.location.y) / 2
        return CGPoint(x: x, y: 1 - y)   // Vision 은 좌하단 기준이라 뒤집는다
    }

    func reset() { recent = []; shape = .none; palm = nil }
}


// MARK: - AR 무대 (평면 감지 없음)
//
// 바닥을 찾지 않는다. 카메라 앞 일정한 거리에 양파카를 두고, 카메라 영상만 배경으로 쓴다.
// 테스트 UI 단계에서는 이것으로 충분하고, 평면 감지는 Technical Viability 이후로 미룬다.

private struct PawARStageView: UIViewRepresentable {
    let controller: PetController
    let hands: HandTracker

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.automaticallyConfigureSession = false

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = []                   // 평면 감지 안 함
        config.environmentTexturing = .automatic     // 주변 밝기를 반영해 어둡게 깔리는 것을 막는다

        // 내 손이 양파카 앞에 보이게 한다.
        // 이게 없으면 실제 손이 항상 양파카 뒤로 가려져서 "손을 내민다"가 성립하지 않는다.
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentation) {
            config.frameSemantics.insert(.personSegmentation)
        }
        view.session.delegate = context.coordinator
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        // 카메라 기준으로 고정 — 폰을 움직이면 양파카도 같이 따라온다
        let anchor = AnchorEntity(.camera)
        let holder = Entity()
        // 모델은 발바닥이 원점이고 위로 자란다. 키가 0.40m이므로 몸 한가운데는 holder 기준 +0.20.
        // 화면 중앙보다 살짝 위에 몸통 가운데가 오도록 holder 를 그만큼 내려서 둔다.
        holder.position = SIMD3<Float>(0, -0.12, -0.62)
        holder.scale = SIMD3<Float>(repeating: 0.28)
        holder.addChild(controller.root)
        anchor.addChild(holder)

        // 조명을 직접 달아준다. AR에서는 환경광만으로 흰 양파카가 회색으로 깔린다.
        let key = DirectionalLight()
        key.light.intensity = 6000
        key.light.color = .white
        key.shadow = nil                              // 자기 그림자로 얼굴이 어두워지는 것을 막는다
        key.look(at: SIMD3<Float>(0, 0.02, -0.62),
                 from: SIMD3<Float>(0.5, 0.7, 0.3), relativeTo: nil)
        anchor.addChild(key)

        let fill = DirectionalLight()
        fill.light.intensity = 3500
        fill.shadow = nil
        fill.look(at: SIMD3<Float>(0, 0.02, -0.62),
                  from: SIMD3<Float>(-0.6, 0.2, 0.5), relativeTo: nil)
        anchor.addChild(fill)

        let back = DirectionalLight()
        back.light.intensity = 2200
        back.shadow = nil
        back.look(at: SIMD3<Float>(0, 0.02, -0.62),
                  from: SIMD3<Float>(0, -0.2, -1.5), relativeTo: nil)
        anchor.addChild(back)

        view.scene.addAnchor(anchor)

        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(hands: hands) }

    final class Coordinator: NSObject, ARSessionDelegate {
        let hands: HandTracker
        init(hands: HandTracker) { self.hands = hands }
        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            hands.process(frame.capturedImage)
        }
    }
}


// MARK: - 손 훈련 기록 (관찰용)
//
// 검증 기준
//   ① 6/8명 이상이 훈련 후 별도 설명 없이 학습시킨 행동을 3회 중 2회 이상 다시 유도한다
//   ② 5/8명 이상이 요구되지 않은 추가 훈련·재시도를 1회 이상 자발적으로 시도한다

struct PawRecord: Codable {
    var learned: Bool = false
    var learnedAt: Date?
    /// 요구된 재유도 — 처음 3회만
    var promptedTries: Int = 0
    var promptedSuccesses: Int = 0
    /// 자발적 행동 — 3회를 넘긴 유도 + 다시 가르치기
    var voluntaryPrompts: Int = 0
    var voluntaryRetrainings: Int = 0
    var treats: Int = 0

    var meetsRecallCriterion: Bool { promptedSuccesses >= 2 }
    var meetsVoluntaryCriterion: Bool { voluntaryPrompts + voluntaryRetrainings >= 1 }
}

final class PawStore: ObservableObject {
    @Published private(set) var record = PawRecord()
    private let key = "training.paw.v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let r = try? JSONDecoder().decode(PawRecord.self, from: d) { record = r }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(record) { UserDefaults.standard.set(d, forKey: key) }
    }

    func finishLearning() {
        record.learned = true
        record.learnedAt = Date()
        save()
    }

    func addTreat() { record.treats += 1; save() }

    /// 재유도 1회. 처음 3회만 기준 ①에 들어가고, 그 뒤는 자발적 시도로 센다.
    func logPrompt(succeeded: Bool) {
        if record.promptedTries < 3 {
            record.promptedTries += 1
            if succeeded { record.promptedSuccesses += 1 }
        } else {
            record.voluntaryPrompts += 1
        }
        save()
    }

    func logRetraining() { record.voluntaryRetrainings += 1; save() }

    /// 참가자 교체용 — 학습 여부와 관찰 기록을 모두 지운다
    func reset() { record = PawRecord(); save(); PawLesson.resetGuides() }

    /// 기록은 두고 튜토리얼만 다시 보이게 한다 (단계 문구 확인용)
    func replayTutorial() {
        record.learned = false
        record.learnedAt = nil
        save()
        PawLesson.resetGuides()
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

    /// 들으려는 말. 한국어 인식이 고유명사에 약해 오인식 표기를 함께 넣는다.
    private let keywords: [String]

    init(keywords: [String] = ["양파카", "양파까", "양파가", "얌파카", "양빠카", "양파 카"]) {
        self.keywords = keywords
    }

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

    /// 성공 연출 — 앞발을 들면서 가까이 다가와 커지고, 몸을 살짝 틀어 든 앞발을 보여준 뒤
    /// 다시 작아져 제자리로 돌아간다. 작게 서 있으면 앞발을 들어도 눈에 띄지 않는다.
    func playPawShowcase(hold: TimeInterval = 2.0) {
        let base = rest(of: root)
        let k: Float = 1.6

        var big = base
        big.scale = base.scale * k
        // 모델은 발바닥이 원점이라 그냥 키우면 위로 솟는다. 커진 만큼 내려 화면 안에 둔다.
        big.translation.y = base.translation.y - 0.5 * (k - 1)
        big.translation.z = base.translation.z + 0.12
        // 오른쪽으로 살짝 — 정면에서는 앞발이 몸에 가려 잘 안 보인다
        big.rotation = simd_quatf(angle: -0.5, axis: SIMD3<Float>(0, 1, 0)) * base.rotation

        // ① 먼저 몸을 돌리며 가까이 온다
        root.move(to: big, relativeTo: root.parent, duration: 0.5, timingFunction: .easeOut)

        // ② 다 돌아선 뒤에 앞발을 든다. 동시에 하면 확대에 묻혀 앞발이 안 보인다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self else { return }
            self.playPawHold(hold)
        }

        // ③ 앞발을 내리고 제자리로 (playPawHold 는 올리는 데 0.3, 내리는 데 0.3이 더 든다)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65 + 0.3 + hold + 0.3) { [weak self] in
            guard let self else { return }
            self.restore(self.root, duration: 0.5)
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

    // MARK: 자발 행동 — 개 훈련의 '포착' 단계용

    /// 앞발을 들고 잠시 유지한다. 유지 시간이 곧 사용자가 알아볼 수 있는 창이다.
    func playPawHold(_ hold: TimeInterval) {
        guard let pivot = pawPivot else { return }
        let base = rest(of: pivot)
        var raised = base
        raised.rotation = simd_quatf(angle: -1.7, axis: SIMD3<Float>(1, 0, 0)) * base.rotation
        pivot.move(to: raised, relativeTo: pivot.parent, duration: 0.3, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + hold) { [weak self] in
            guard let self else { return }
            self.restore(pivot, duration: 0.3)
        }
    }

    /// 두리번거린다
    func playLookAround() {
        let base = rest(of: tilt)
        var left = base
        left.rotation = simd_quatf(angle: 0.3, axis: SIMD3<Float>(0, 1, 0)) * base.rotation
        var right = base
        right.rotation = simd_quatf(angle: -0.3, axis: SIMD3<Float>(0, 1, 0)) * base.rotation
        tilt.move(to: left, relativeTo: tilt.parent, duration: 0.45, timingFunction: .easeInOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.tilt.move(to: right, relativeTo: self.tilt.parent, duration: 0.7, timingFunction: .easeInOut)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                self.restore(self.tilt, duration: 0.45)
            }
        }
    }

    /// 귀만 쫑긋
    func playEarPerk() {
        for ear in ears {
            let base = rest(of: ear)
            var up = base
            up.rotation = simd_quatf(angle: 0.38, axis: SIMD3<Float>(1, 0, 0)) * base.rotation
            ear.move(to: up, relativeTo: ear.parent, duration: 0.2, timingFunction: .easeOut)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self else { return }
                self.restore(ear, duration: 0.3)
            }
        }
    }

    /// 기지개
    func playStretch() {
        let base = rest(of: breath)
        var wide = base
        wide.scale = SIMD3<Float>(base.scale.x * 1.06, base.scale.y * 0.94, base.scale.z * 1.06)
        breath.move(to: wide, relativeTo: breath.parent, duration: 0.5, timingFunction: .easeInOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self else { return }
            self.restore(self.breath, duration: 0.5)
        }
    }

    /// 간식을 받고 기뻐한다 — 작게 두 번 통통
    func playTreat() {
        let base = rest(of: root)
        var up = base
        up.translation.y += 0.07
        root.move(to: up, relativeTo: root.parent, duration: 0.14, timingFunction: .easeOut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.root.move(to: base, relativeTo: self.root.parent, duration: 0.14, timingFunction: .easeIn)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                var up2 = base
                up2.translation.y += 0.045
                self.root.move(to: up2, relativeTo: self.root.parent, duration: 0.12, timingFunction: .easeOut)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
                    self.restore(self.root, duration: 0.14)
                }
            }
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
    @StateObject private var paw = PawStore()
    @State private var phase: TrainingPhase = .dictionary

    var body: some View {
        content
            .environmentObject(store)
            .environmentObject(background)
            .environmentObject(paw)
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
            if action == .paw {
                // 처음이면 4단계 튜토리얼과 함께, 두 번째부터는 안내 없이.
                // 안내를 다시 띄우지 않는 것이 검증 기준 ①("별도 설명 없이")의 조건이다.
                PawARScreen(pet: pet, isReview: paw.record.learned) {
                    phase = .dictionary
                }
            } else {
                SessionScreen(action: action, pet: pet) { attempts in
                    phase = .success(action, attempts: attempts)
                } onQuit: {
                    phase = .dictionary
                }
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
    @EnvironmentObject private var paw: PawStore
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
        .confirmationDialog("무엇을 되돌릴까요?",
                            isPresented: $showsResetConfirm,
                            titleVisibility: .visible) {
            // 참가자를 바꿀 때
            Button("모두 지우기 (참가자 교체)", role: .destructive) {
                store.clear()
                paw.reset()
            }
            // 기록은 두고 안내만 다시 보고 싶을 때
            Button("튜토리얼만 다시 보기") { paw.replayTutorial() }
            Button("취소", role: .cancel) {}
        } message: {
            Text("모두 지우기: 시도·성공·함께한 시간과 학습 여부, 관찰 기록이 사라집니다.\n튜토리얼만 다시 보기: 기록은 그대로 두고 1~4단계 안내가 다시 나옵니다.")
        }
    }

    private func cell(_ action: TrainingAction) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(action.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(action.isTrainable ? Color.primary : Color.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let line = recordLine(action) {
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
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
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Spacer()
                Button(action: onStart) {
                    Text("시작하기")
                        .font(.title3.weight(.semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 24)
                Button("사전으로", action: onBack)
                    .font(.body).tint(.secondary)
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


// MARK: - 손 훈련 (AR)
//
// 실제로 개에게 '손'을 가르치는 순서를 그대로 따른다.
//   1단계  간식을 터치해 손에 쥐어보세요
//   2단계  손을 내밀어 간식을 손에 쥐어보세요        — 주먹을 쥐면 간식이 손에 들어간다
//   3단계  양파카의 반응을 보고, '손'을 내밀면 간식을 주세요 — 갸웃을 반복하다 5번째에 앞발
//   4단계  양파카가 손을 성공하면, 손을 펴서 간식을 주세요
//
// 두 번째부터는 튜토리얼을 띄우지 않고, 2번째 시도에 성공한다.

/// 지금 무엇을 하는 중인가. 단계로 잠그지 않고, 안내를 언제 띄울지만 정한다.
private enum PawLesson: Int {
    case prepare   // 손을 펼치면 간식이 준비된다
    case call      // 손을 펼친 채 "손!" 이라고 말한다
    case give      // 간식을 집어서 준다

    /// 안내를 띄운 상태인가 — 한 번 닫으면 그 판에서는 다시 안 뜬다
    private static var dismissed: Set<Int> = []

    var guide: (String, String)? {
        guard !Self.dismissed.contains(rawValue) else { return nil }
        switch self {
        case .prepare: return ("1단계", "‘간식 준비하기’를 눌러 간식을 꺼내세요")
        case .call:    return ("2단계", "손을 펼친 채 양파카를 보며 ‘손!’ 이라고 말해보세요")
        case .give:    return ("3단계", "간식을 집었다가(주먹) 손을 펴서 주세요")
        }
    }

    var gesture: HandGesture? {
        switch self {
        case .prepare: return .tap
        case .call:    return .openSpeak
        case .give:    return .fist
        }
    }

    mutating func dismissGuide() { Self.dismissed.insert(rawValue) }
    mutating func showGuide() { Self.dismissed.remove(rawValue) }
    static func resetGuides() { dismissed.removeAll() }
}


// MARK: 손 동작 안내 — 선 일러스트

private enum HandGesture { case tap, fist, fistSpeak, open, openSpeak }

private struct HandIllustration: View {
    let gesture: HandGesture

    private let ink = Color.white
    private let weight: CGFloat = 2.5

    var body: some View {
        ZStack {
            switch gesture {
            case .tap:       tapHand
            case .fist:      fistHand
            case .fistSpeak: ZStack { fistHand; bubble }
            case .open:      openHand
            case .openSpeak: ZStack { openHand; bubble }
            }
        }
        .frame(width: 140, height: 150)
    }

    /// 둥근 막대 하나 — 손가락·손바닥의 기본 단위
    private func bar(_ w: CGFloat, _ h: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ rot: Double = 0) -> some View {
        RoundedRectangle(cornerRadius: min(w, h) / 2)
            .stroke(ink, lineWidth: weight)
            .frame(width: w, height: h)
            .rotationEffect(.degrees(rot))
            .offset(x: dx, y: dy)
    }

    private func dot(_ d: CGFloat, _ dx: CGFloat, _ dy: CGFloat) -> some View {
        Circle().stroke(ink, lineWidth: weight)
            .frame(width: d, height: d)
            .offset(x: dx, y: dy)
    }

    // 편 손
    private var openHand: some View {
        ZStack {
            bar(68, 52, 0, 26)            // 손바닥
            bar(16, 54, -22, -14)         // 검지
            bar(16, 64, -4, -20)          // 중지
            bar(16, 58, 14, -16)          // 약지
            bar(15, 46, 31, -8)           // 새끼
            bar(16, 46, -38, 20, -38)     // 엄지
        }
    }

    // 주먹
    private var fistHand: some View {
        ZStack {
            bar(70, 58, 0, 20)            // 손등
            dot(18, -25, -14)             // 관절 넷
            dot(18, -8, -18)
            dot(18, 9, -16)
            dot(17, 25, -10)
            bar(16, 40, -33, 22, -72)     // 엄지가 가로질러 감김
        }
    }

    // 검지로 탭
    private var tapHand: some View {
        ZStack {
            bar(66, 52, 4, 28)            // 주먹 쥔 손
            dot(16, -6, -2)
            dot(16, 10, 0)
            dot(15, 25, 4)
            bar(16, 56, -24, -22)         // 뻗은 검지
            // 두드림 파문
            Circle().trim(from: 0.55, to: 0.95)
                .stroke(ink, style: StrokeStyle(lineWidth: weight, lineCap: .round))
                .frame(width: 42, height: 42).offset(x: -24, y: -56)
            Circle().trim(from: 0.58, to: 0.92)
                .stroke(ink.opacity(0.6), style: StrokeStyle(lineWidth: weight, lineCap: .round))
                .frame(width: 62, height: 62).offset(x: -24, y: -64)
        }
    }

    // "손!" 말풍선
    private var bubble: some View {
        Text("손!")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(ink)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .overlay { Capsule().stroke(ink, lineWidth: weight) }
            .offset(x: 48, y: -52)
    }
}


private struct PawARScreen: View {
    @ObservedObject var pet: PetController
    let isReview: Bool
    var onQuit: () -> Void

    @EnvironmentObject private var store: TrainingStore
    @EnvironmentObject private var paw: PawStore
    @StateObject private var hands = HandTracker()
    @StateObject private var voice = NameListener(keywords: ["손", "쏜", "송", "선", "혼"])

    @State private var lesson: PawLesson = .prepare
    @State private var treatReady = false     // 받침대 위에 간식이 놓여 있는가
    @State private var treatInHand = false    // 집어서 손에 쥐고 있는가
    @State private var offers = 0             // 이번 판에서 "손!" 이라고 말한 횟수
    @State private var round = 0              // 몇 번째 성공까지 왔는가 (0,1,2...)
    @State private var petDidPaw = false      // 양파카가 지금 앞발을 들고 있는가
    @State private var confused = false
    @State private var celebrate = false
    @State private var busy = false
    @State private var toast: String?
    @State private var lastActionAt = Date()
    @State private var showStuckHint = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// 첫 성공은 5번 만에, 두 번째는 3번, 그 뒤로는 한 번에.
    /// 안내가 아니라 양파카의 반응 속도로 "점점 잘 알아듣는다"를 보여준다.
    private var successAt: Int {
        let done = (isReview ? 3 : 0) + round
        switch done {
        case 0: return 5
        case 1: return 3
        default: return 1
        }
    }

    /// 안내는 첫 판에만. 두 번째부터는 스스로 하는지를 봐야 한다.
    private var showsGuide: Bool { !isReview && round == 0 }

    var body: some View {
        ZStack {
            stage
            sceneLayer
            bottomHint
            if showsGuide, let g = lesson.guide { guideOverlay(g.0, g.1) }
            topBar
        }
        .navigationBarHidden(true)
        .task(id: lessonKey) {
            guard showsGuide, lesson.guide != nil else { return }
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { lesson.dismissGuide() }
        }
        .onAppear { resetAll() }
        .onDisappear {
            voice.stop(); store.flush()
            pet.stopBreathing(); pet.resetPose()
        }
        .onReceive(ticker) { _ in
            store.addSecond(.paw)
            // 막혀 있으면 슬쩍 한 줄. 처음부터 설명하지 않고 멈췄을 때만 돕는다.
            showStuckHint = Date().timeIntervalSince(lastActionAt) > 12
        }
        .onChange(of: hands.shape) { _, shape in handChanged(shape) }
    }

    private var lessonKey: String { "\(lesson.rawValue)-\(round)" }

    // MARK: AR

    @ViewBuilder
    private var stage: some View {
        switch pet.state {
        case .ready:
            PawARStageView(controller: pet, hands: hands).ignoresSafeArea()
        case .loading:
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("양파카를 부르는 중").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                }
            }
        case .failed(let r):
            ZStack { Color.black.ignoresSafeArea(); Text(r).font(.subheadline).foregroundStyle(.white) }
        }
    }

    // MARK: 화면 위 요소

    @ViewBuilder
    private var sceneLayer: some View {
        GeometryReader { geo in
            ZStack {
                // 꺼낸 간식은 받침대 위에 놓여 있다. 집으면 손으로 옮겨간다.
                if treatReady || treatInHand {
                    treatStand(hasCarrot: treatReady)
                        .position(x: 78, y: geo.size.height - 58)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 집은 뒤에는 손을 따라다닌다
                if treatInHand {
                    Text("🥕").font(.system(size: 56))
                        .shadow(color: .black.opacity(0.45), radius: 6)
                        .position(
                            x: (hands.palm?.x ?? 0.5) * geo.size.width,
                            y: (hands.palm?.y ?? 0.7) * geo.size.height
                        )
                        .animation(.easeOut(duration: 0.12), value: hands.palm)
                }

                if confused {
                    Text("?").font(.system(size: 96, weight: .bold))
                        .foregroundStyle(.white).shadow(radius: 6)
                        .position(x: geo.size.width * 0.72, y: geo.size.height * 0.30)
                }

                if celebrate {
                    HStack(spacing: 24) {
                        Text("❤️").font(.system(size: 46))
                        Text("🥕").font(.system(size: 54))
                        Text("❤️").font(.system(size: 40))
                    }
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.24)
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: treatReady)
        .animation(.easeInOut(duration: 0.25), value: confused)
        .animation(.spring(duration: 0.4), value: celebrate)
    }

    /// 간식 받침대
    private func treatStand(hasCarrot: Bool) -> some View {
        let wood = Color(red: 0.62, green: 0.35, blue: 0.13)
        return VStack(spacing: 0) {
            Text("🥕")
                .font(.system(size: 34))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                .offset(y: 6)
                .opacity(hasCarrot ? 1 : 0)
            RoundedRectangle(cornerRadius: 3)
                .fill(wood)
                .frame(width: 112, height: 15)
            Rectangle()
                .fill(wood.opacity(0.92))
                .frame(width: 74, height: 56)
        }
        .shadow(color: .black.opacity(0.25), radius: 7, y: 3)
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack {
                iconButton("chevron.left") { voice.stop(); store.flush(); onQuit() }
                Spacer()
                Text("손 훈련하는 중")
                    .font(.headline)
                    .foregroundStyle(.white).shadow(radius: 3)
                Spacer()
                iconButton("questionmark") { withAnimation { lesson.showGuide() } }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            if round > 0 || isReview { statusBar.padding(.top, 10) }
            Spacer()
        }
    }

    private func iconButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white).shadow(radius: 3)
                .frame(width: 48, height: 48)
                .background(.black.opacity(0.28), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var statusBar: some View {
        let r = store.record(for: .paw)
        return HStack(spacing: 0) {
            stat("\(r.attemptCount)", "시도")
            stat("\(r.successCount)", "성공")
            stat(TimeText.short(r.trainedSeconds), "함께한 시간")
        }
        .foregroundStyle(.white).shadow(radius: 3)
        .padding(.horizontal, 26)
    }

    private func stat(_ v: String, _ k: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.title3.weight(.bold).monospacedDigit())
            Text(k).font(.caption).opacity(0.85)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var bottomHint: some View {
        VStack {
            Spacer()

            // 1단계에서만 나오는 버튼. 누르면 간식이 받침대 위에 나타난다.
            if !treatReady, !treatInHand {
                Button { prepareTreat() } label: {
                    Text("간식 준비하기")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 17)
                        .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 34)
            }

            if treatReady || treatInHand, let text = toast ?? stuckText {
                Text(text)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.black.opacity(0.42), in: Capsule())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 132)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    /// 멈춰 있을 때만 나오는 한 줄
    private var stuckText: String? {
        guard showStuckHint else { return nil }
        if treatInHand { return "손을 펴서 간식을 주세요" }
        if !treatReady { return nil }
        if !petDidPaw { return "손을 펼친 채 ‘손!’ 이라고 말해보세요" }
        return "주먹을 쥐어 간식을 집어보세요"
    }

    private func guideOverlay(_ title: String, _ text: String) -> some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 26) {
                if let g = lesson.gesture { HandIllustration(gesture: g) }
                VStack(spacing: 10) {
                    Text(title).font(.headline).foregroundStyle(.white)
                    Text(text)
                        .font(.title3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                }
                Text("잠시 뒤 시작해요 · 탭하면 바로")
                    .font(.footnote).foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { lesson.dismissGuide() } }
        .transition(.opacity)
    }

    // MARK: 흐름 — 단계로 막지 않는다
    //
    // 간식은 언제든 쥘 수 있고 언제든 줄 수 있다.
    // 양파카가 손을 하기 전에 주면 그냥 받아먹을 뿐, 벌은 없고 학습도 쌓이지 않는다.

    private func handChanged(_ shape: HandShape) {
        guard !busy else { return }
        lastActionAt = Date()
        showStuckHint = false

        if shape == .fist, treatReady, !treatInHand {
            pickUp()
        } else if shape == .open, treatInHand {
            giveTreat()
        }
    }

    /// 주먹을 쥐면 받침대의 간식을 집는다
    private func pickUp() {
        withAnimation(.easeOut(duration: 0.2)) {
            treatReady = false
            treatInHand = true
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        lastActionAt = Date()
        showStuckHint = false
    }

    /// 버튼을 누르면 받침대 위에 간식이 나타난다
    private func prepareTreat() {
        guard !treatReady else { return }
        withAnimation(.spring(duration: 0.45)) { treatReady = true; treatInHand = false }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        lastActionAt = Date()
        showStuckHint = false
        lesson = .call
    }

    /// 집은 손을 펴면 간식이 건네진다. 결과는 양파카가 손을 했는지에 달려 있다.
    private func giveTreat() {
        withAnimation { treatInHand = false }
        busy = true
        if petDidPaw {
            reward()
        } else {
            // 그냥 받아먹는다. 실패가 아니라 아무 일도 일어나지 않는 것에 가깝다.
            pet.playTreat()
            flash("그냥 받아먹었어요. 손을 성공하면 주세요")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                lesson = .prepare
                busy = false
            }
        }
    }

    /// "손!" 이라고 외쳤을 때
    private func heardCue() {
        guard !busy, treatReady, !treatInHand, !petDidPaw, hands.shape == .open else { return }
        lastActionAt = Date()
        showStuckHint = false
        busy = true
        offers += 1

        let succeeded = offers >= successAt
        store.addAttempt(.paw, succeeded: succeeded)
        if isReview || round > 0 { paw.logPrompt(succeeded: succeeded) }

        if succeeded {
            petDidPaw = true
            pet.playPawShowcase(hold: 2.6)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            // 앞발이 다 올라온 뒤(약 0.95초)에 다음 안내를 띄운다
            if showsGuide { DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { lesson = .give } }
            else { lesson = .give }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { busy = false }
        } else {
            pet.playTilt()
            withAnimation { confused = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation { confused = false }
                busy = false
            }
        }
    }

    private func reward() {
        pet.playTreat()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation { celebrate = true }
        if round == 0 && !isReview { paw.finishLearning() }
        paw.addTreat()
        store.flush()

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { celebrate = false }
            round += 1
            offers = 0
            petDidPaw = false
            treatInHand = false
            lesson = .prepare
            hands.reset()
            lastActionAt = Date()
            busy = false
        }
    }

    private func flash(_ text: String) {
        toast = text
        let shown = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { if toast == shown { toast = nil } }
    }

    private func resetAll() {
        lesson = .prepare
        treatReady = false; treatInHand = false; offers = 0; round = 0
        petDidPaw = false; confused = false; celebrate = false; busy = false
        toast = nil; showStuckHint = false; lastActionAt = Date()
        hands.reset()
        pet.resetPose(); pet.startBreathing()
        voice.start { heardCue() }     // 마이크는 화면 내내 열어둔다 — 언제든 부를 수 있어야 한다
    }
}


// MARK: - 손 훈련 — 개 훈련 방식 (포착 → 신호 붙이기)
//
// 실제로 개에게 '손'을 가르치는 순서를 그대로 따른다.
//   ① 포착      양파카가 스스로 이것저것 한다. 우연히 앞발을 든 순간 간식을 주면 그 행동이 잦아진다.
//   ② 신호 붙이기  앞발이 자주 나오면 "손!" 이라고 말한 뒤 앞발이 나올 때 간식을 준다.
//
// 타이밍 압박을 만들지 않는다. 정확한 순간을 맞히는 게임이 되면
// 설계서 1번 절대 원칙(게임 보상 구조 지양)과 충돌한다.

private enum PawStage { case capture, cue }
private enum PawIdleMove: CaseIterable { case tilt, earPerk, lookAround, stretch }

private struct PawTrainScreen: View {
    @ObservedObject var pet: PetController
    var onFinish: (Int) -> Void
    var onQuit: () -> Void

    @EnvironmentObject private var store: TrainingStore
    @EnvironmentObject private var background: BackgroundStore
    @EnvironmentObject private var paw: PawStore

    @State private var stage: PawStage = .capture
    @State private var captures = 0
    @State private var links = 0
    @State private var treats = 0
    @State private var pawIsUp = false
    @State private var waitingForCue = false
    @State private var toast: String?
    @State private var showsStageChange = false

    private let CAPTURES_NEEDED = 2
    private let LINKS_NEEDED = 2
    private let PAW_HOLD: TimeInterval = 2.6

    private let idleTimer = Timer.publish(every: 2.7, on: .main, in: .common).autoconnect()
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            TrainingBackground(background: background)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                petStage
                Spacer(minLength: 0)
                Text(toast ?? guidance)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(height: 44).padding(.horizontal, 24)
                    .animation(.easeInOut(duration: 0.2), value: toast)
                controls
            }
            .padding(.bottom, 24)
            if showsStageChange { stageChangeOverlay }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("사전으로") { store.flush(); onQuit() }.tint(.secondary)
            }
        }
        .onReceive(ticker) { _ in store.addSecond(.paw) }
        .onReceive(idleTimer) { _ in if stage == .capture { doIdleMove() } }
        .onAppear {
            pet.resetPose(); pet.startBreathing()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { doIdleMove() }
        }
        .onDisappear { store.flush(); pet.stopBreathing(); pet.resetPose() }
    }

    @ViewBuilder
    private var petStage: some View {
        Group {
            switch pet.state {
            case .loading:
                VStack(spacing: 10) { ProgressView(); Text("양파카를 부르는 중").font(.caption).foregroundStyle(.secondary) }
            case .failed(let r): Text(r).font(.footnote).foregroundStyle(.secondary)
            case .ready: PetStageView(controller: pet)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 430)
    }

    private var guidance: String {
        if stage == .capture {
            return captures == 0 ? "양파카가 이것저것 해보고 있어요"
                                 : "앞발을 들었을 때 간식을 주면 기억해요"
        }
        return links == 0 ? "아직 무슨 말인지 모르는 것 같아요"
                          : "알아들은 것 같은데 망설이고 있어요"
    }

    @ViewBuilder
    private var controls: some View {
        VStack(spacing: 10) {
            if stage == .cue {
                Button { sayCue() } label: {
                    Text("\"손!\" 하고 말하기")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                        .background(waitingForCue ? Color.gray : Color.black,
                                    in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(waitingForCue)
            }
            // 간식은 언제든 줄 수 있다. 개수를 두지 않는다 — 재화가 되면 게임이 된다.
            Button { giveTreat() } label: {
                Text("간식 주기")
                    .font(.headline)
                    .foregroundStyle(stage == .cue ? .black : .white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(stage == .cue ? Color.black.opacity(0.08) : Color.black,
                                in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 24)
    }

    private var stageChangeOverlay: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("앞발을 자주 들게 됐어요").font(.title3).foregroundStyle(.white)
                Text("이제 이 행동에 이름을 붙여줄 차례예요")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                Button("알겠어요") { withAnimation { showsStageChange = false } }
                    .font(.headline).tint(.white).padding(.top, 6)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 40)
        }
        .transition(.opacity)
    }

    private var pawChance: Double { min(0.6, 0.3 + Double(captures) * 0.15) }

    private func doIdleMove() {
        guard !pawIsUp, !waitingForCue, !showsStageChange else { return }
        if Double.random(in: 0...1) < pawChance {
            raisePaw()
        } else {
            switch PawIdleMove.allCases.randomElement()! {
            case .tilt: pet.playTilt()
            case .earPerk: pet.playEarPerk()
            case .lookAround: pet.playLookAround()
            case .stretch: pet.playStretch()
            }
        }
    }

    private func raisePaw() {
        pawIsUp = true
        pet.playPawHold(PAW_HOLD)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + PAW_HOLD) {
            pawIsUp = false
            waitingForCue = false
        }
    }

    private func giveTreat() {
        treats += 1
        paw.addTreat()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        pet.playTreat()

        guard pawIsUp else {
            flash("좋아하지만, 무엇 때문인지는 모르는 눈치예요")
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        if stage == .capture {
            captures += 1
            store.addAttempt(.paw, succeeded: true)
            flash("방금 그거예요")
            if captures >= CAPTURES_NEEDED {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    withAnimation { showsStageChange = true }
                    stage = .cue
                }
            }
        } else {
            links += 1
            store.addAttempt(.paw, succeeded: true)
            flash("말과 행동이 이어졌어요")
            if links >= LINKS_NEEDED {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    paw.finishLearning()
                    store.flush()
                    onFinish(treats)
                }
            }
        }
    }

    /// 타이밍을 맞힐 필요는 없다 — 말하면 앞발이 나올 확률이 오른다.
    private func sayCue() {
        guard !waitingForCue, !pawIsUp else { return }
        waitingForCue = true
        flash("손!")
        let chance = min(0.85, 0.5 + Double(links) * 0.25)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if Double.random(in: 0...1) < chance {
                raisePaw()
                flash("지금 간식을 주세요")
            } else {
                pet.playTilt()
                waitingForCue = false
                store.addAttempt(.paw, succeeded: false)
            }
        }
    }

    private func flash(_ text: String) {
        toast = text
        let shown = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { if toast == shown { toast = nil } }
    }
}


// MARK: - 기억하는지 보는 화면
//
// 기준 ①이 "별도 설명 없이"이므로 안내 문구를 두지 않는다.
// 기준 ②가 "요구되지 않은 자발적 시도"이므로 더 하라고 부추기지도 않는다.

private struct PawRecallScreen: View {
    @ObservedObject var pet: PetController
    var onQuit: () -> Void

    @EnvironmentObject private var store: TrainingStore
    @EnvironmentObject private var background: BackgroundStore
    @EnvironmentObject private var paw: PawStore

    @State private var waiting = false
    @State private var pawIsUp = false
    @State private var showsRetrain = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            TrainingBackground(background: background)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                petStage
                Spacer(minLength: 0)
                controls
            }
            .padding(.bottom, 24)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("사전으로") { store.flush(); onQuit() }.tint(.secondary)
            }
        }
        .onReceive(ticker) { _ in store.addSecond(.paw) }
        .onAppear { pet.resetPose(); pet.startBreathing() }
        .onDisappear { store.flush(); pet.stopBreathing(); pet.resetPose() }
        .confirmationDialog("다시 가르칠까요?", isPresented: $showsRetrain, titleVisibility: .visible) {
            Button("처음부터 다시") { paw.logRetraining(); paw.reset() }
            Button("취소", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var petStage: some View {
        Group {
            switch pet.state {
            case .loading:
                VStack(spacing: 10) { ProgressView(); Text("양파카를 부르는 중").font(.caption).foregroundStyle(.secondary) }
            case .failed(let r): Text(r).font(.footnote).foregroundStyle(.secondary)
            case .ready: PetStageView(controller: pet)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 470)
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Button { prompt() } label: {
                Text("\"손!\" 하고 말하기")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(waiting ? Color.gray : Color.black,
                                in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(waiting)

            // 부추기지 않는다. 눈에 띄지 않게 두고, 누를지는 참가자가 정한다.
            Button("다시 가르치기") { showsRetrain = true }
                .font(.footnote).tint(.secondary)
        }
        .padding(.horizontal, 24)
    }

    /// 배운 뒤라 성공률이 높다. 다만 늘 성공하면 기계가 되므로 완전하지는 않다.
    private func prompt() {
        guard !waiting, !pawIsUp else { return }
        waiting = true
        let succeeded = Double.random(in: 0...1) < 0.8
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            paw.logPrompt(succeeded: succeeded)
            store.addAttempt(.paw, succeeded: succeeded)
            if succeeded {
                pawIsUp = true
                pet.playPawHold(2.2)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    pawIsUp = false; waiting = false
                }
            } else {
                pet.playTilt()
                waiting = false
            }
        }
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
