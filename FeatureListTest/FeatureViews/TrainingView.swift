import SwiftUI
import SceneKit
import CoreMotion
import PhotosUI

// =====================================================================
// 훈련 화면 — PoC 변형 비교용
//
// 사양: 프로젝트 문서 "훈련-화면-구현-사양.md"
// 방침: 파일을 추가하면 project.pbxproj 충돌이 나므로 이 한 파일에 전부 넣는다.
//
// 담고 있는 것: 사전 / 가이드 / 훈련 중 / 성공  +  비교 설정 패널
// 아직 없는 것: 공간 축의 AR·전면카메라, 입력 축의 마이크
//              (Info.plist 사용 설명 키가 필요해 별도 단계로 뺌)
// =====================================================================


// MARK: - 훈련 항목

/// 사전에 표시할 10개. 1~3번만 훈련 가능하고 나머지는 커버만.
/// 정렬은 이 선언 순서로 고정한다. 학습 여부로 순서가 바뀌면 순위표가 된다.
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

    var isTrainable: Bool { rawValue <= 3 }

    /// 가이드 한 문장 (채택안 C)
    var guideText: String {
        switch self {
        case .paw:            return "화면에 손바닥을 내밀듯 손을 올려보세요"
        case .comeWhenCalled: return "양파카의 이름을 불러보세요"
        case .wink:           return "양파카를 보면서 한쪽 눈을 감아보세요"
        default:              return ""
        }
    }

    /// bodyTap 입력에서 눌러야 하는 부위
    var tapTargetKey: String {
        switch self {
        case .paw:            return "Arm"
        case .comeWhenCalled: return "Body"
        case .wink:           return "Eye"
        default:              return "Body"
        }
    }

    /// 훈련 가능한 3종만
    static var trainable: [TrainingAction] { allCases.filter(\.isTrainable) }
}


// MARK: - 기록

/// 필기 누적을 대체하는 누적 지표.
/// 최근성("마지막 훈련 3일 전")은 절대 넣지 않는다 — 공백이 곧 방치 신호가 되어 검증 질문 ④를 깎는다.
struct TrainingProgress {
    var startedOn: Date?
    var attemptCount: Int = 0
    var trainedSeconds: Int = 0
    var learnedInApp: Bool = false
    /// Physical Pet에서 할 수 있게 됐는가 — 하드웨어가 없으므로 PoC 내내 false
    var learnedTogether: Bool = false

    var hasRecord: Bool { attemptCount > 0 }
}

final class TrainingStore: ObservableObject {
    @Published var progress: [Int: TrainingProgress] = [:]

    init() { seed() }

    func seed() {
        let cal = Calendar.current
        let today = Date()
        progress = [
            TrainingAction.paw.rawValue: TrainingProgress(
                startedOn: cal.date(byAdding: .day, value: -12, to: today),
                attemptCount: 12, trainedSeconds: 23 * 60, learnedInApp: true),
            TrainingAction.comeWhenCalled.rawValue: TrainingProgress(
                startedOn: cal.date(byAdding: .day, value: -4, to: today),
                attemptCount: 4, trainedSeconds: 8 * 60, learnedInApp: true)
        ]
    }

    func clear() { progress = [:] }

    func record(for action: TrainingAction) -> TrainingProgress {
        progress[action.rawValue] ?? TrainingProgress()
    }

    /// 한 번의 훈련 세션이 끝나면 누적한다.
    func finish(action: TrainingAction, attempts: Int, seconds: Int, succeeded: Bool) {
        var p = record(for: action)
        if p.startedOn == nil { p.startedOn = Date() }
        p.attemptCount += attempts
        p.trainedSeconds += seconds
        if succeeded { p.learnedInApp = true }
        progress[action.rawValue] = p
    }
}


// MARK: - 비교 축

enum DictionaryLayout: String, CaseIterable, Identifiable {
    case grid = "그리드", list = "리스트"
    var id: String { rawValue }
}

enum DictionaryItemStyle: String, CaseIterable, Identifiable {
    case petAndTitle = "양파카+제목", titleOnly = "제목만"
    var id: String { rawValue }
}

enum RecordStyle: String, CaseIterable, Identifiable {
    case count = "횟수", time = "시간", both = "둘 다"
    var id: String { rawValue }
}

enum GuideMode: String, CaseIterable, Identifiable {
    case separate = "별도 화면", overlay = "오버레이"
    var id: String { rawValue }
}

enum StageSpace: String, CaseIterable, Identifiable {
    case inApp = "앱 내"
    case photo = "사진 배경"
    var id: String { rawValue }
}

enum InputMode: String, CaseIterable, Identifiable {
    case button = "버튼", bodyTap = "부위 터치"
    var id: String { rawValue }
}

enum PauseStyle: String, CaseIterable, Identifiable {
    case pause = "멈칫", thinking = "고민 동작"
    var id: String { rawValue }
}

enum WrongStyle: String, CaseIterable, Identifiable {
    case otherAction = "다른 행동"
    case halfAction = "하다 만다"
    case reaction = "갸웃·뒷걸음"
    case actionWithText = "다른 행동+문구"
    var id: String { rawValue }
}

enum AttemptDisplay: String, CaseIterable, Identifiable {
    case text = "숫자", dots = "점", hidden = "숨김"
    var id: String { rawValue }
}

/// 모든 비교 축을 한자리에. 실행 중에 바꿀 수 있어야 비교가 된다.
final class TrainingSettings: ObservableObject {
    // 사전
    @Published var layout: DictionaryLayout = .grid
    @Published var itemStyle: DictionaryItemStyle = .petAndTitle
    @Published var recordStyle: RecordStyle = .both
    @Published var showsStartDate: Bool = true
    @Published var showsTogetherColumn: Bool = true

    // 가이드
    @Published var guideMode: GuideMode = .separate

    // 훈련 중
    @Published var space: StageSpace = .inApp
    @Published var input: InputMode = .button
    @Published var pauseStyle: PauseStyle = .thinking
    @Published var pauseSeconds: Double = 0.8
    @Published var wrongStyle: WrongStyle = .otherAction
    @Published var attemptDisplay: AttemptDisplay = .text

    // 성공 (배타가 아니라 누적)
    @Published var successShowsText: Bool = true
    @Published var successHaptic: Bool = true

    // 확률 점증 — 20% → 40% → 60%
    @Published var probEarly: Double = 0.2
    @Published var probMid: Double = 0.4
    @Published var probLate: Double = 0.6

    // 양파카 표현
    @Published var usesPlaceholderPet: Bool = false
    @Published var gyroLook: Bool = true
    /// 모델 자세 — 익스포트 축이 제각각이라 직접 맞춘다 (도 단위)
    @Published var modelPitch: Double = -90
    @Published var modelYaw: Double = 0
    @Published var modelRoll: Double = 0
    /// 카메라 거리 배수 — 작을수록 가까이
    @Published var cameraDistance: Double = 3.2

    /// 시도 횟수 → 확률 / 실패 문구 단계
    func probability(forAttempt n: Int) -> Double {
        switch n {
        case ...2: return probEarly
        case 3...4: return probMid
        default: return probLate
        }
    }

    func failureText(forAttempt n: Int) -> String {
        switch n {
        case ...2: return "아직 무슨 말인지 모르는 것 같아요"
        case 3...4: return "알아들은 것 같은데 망설이고 있어요"
        default: return "거의 다 됐어요"
        }
    }

    var summary: String {
        var p = [layout.rawValue, itemStyle.rawValue, "기록:" + recordStyle.rawValue]
        if showsStartDate { p.append("날짜") }
        if showsTogetherColumn { p.append("함께칸") }
        p += [guideMode.rawValue, space.rawValue, input.rawValue,
              pauseStyle.rawValue, wrongStyle.rawValue, "시도:" + attemptDisplay.rawValue]
        if successShowsText { p.append("성공문구") }
        if successHaptic { p.append("햅틱") }
        return p.joined(separator: " · ")
    }
}


// MARK: - 양파카 씬 (SceneKit)

/// Sheep.usdz는 뼈대·애니메이션이 없는 정지 메시다.
/// 부위별 노드(Arm_R, LidL, Ear_L/R ...)가 분리되어 있어 노드 단위로 움직인다.
///
/// 노드 구조
///   petPivot    ← 시선(자이로) · 다가오기 · 호흡
///     └ orient   ← 사용자가 맞추는 고정 자세 (익스포트 축이 제각각이라 직접 맞춘다)
///         └ gesture ← 갸웃 등 일시적 동작
///             └ 모델
final class PetScene: ObservableObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    @Published var loadState: LoadState = .loading
    @Published var nodeNames: [String] = []
    @Published var loadSeconds: Double = 0

    private let petPivot = SCNNode()
    private let orient = SCNNode()
    private let gesture = SCNNode()

    private var isLoaded = false
    private var manualYaw: Float = 0
    private let motion = CMMotionManager()

    /// 모델을 어느 방향으로 세울지는 익스포트마다 달라 추측할 수 없다.
    /// 설정에서 직접 돌려 맞추고, 정해지면 이 기본값을 바꾼다.
    private(set) var pitchDegrees: Double = -90
    private(set) var yawDegrees: Double = 0
    private(set) var rollDegrees: Double = 0
    private(set) var cameraDistance: Float = 3.2

    enum LoadState: Equatable {
        case loading, ready, failed(String)
    }

    init() {
        setupCamera()
        scene.rootNode.addChildNode(petPivot)
        petPivot.addChildNode(orient)
        orient.addChildNode(gesture)
        applyOrientation()
        load()
    }

    deinit { motion.stopDeviceMotionUpdates() }

    // MARK: 씬 준비

    private func setupCamera() {
        let camera = SCNCamera()
        camera.zNear = 0.01
        camera.zFar = 1000
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, 3)
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .omni
        key.light?.intensity = 900
        key.position = SCNVector3(2, 4, 4)
        scene.rootNode.addChildNode(key)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 500
        scene.rootNode.addChildNode(ambient)
    }

    private func load() {
        let started = CFAbsoluteTimeGetCurrent()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            guard let url = Bundle.main.url(forResource: "Sheep", withExtension: "usdz"),
                  let loaded = try? SCNScene(url: url, options: nil) else {
                DispatchQueue.main.async { self.loadState = .failed("Sheep.usdz를 불러오지 못했습니다") }
                return
            }

            let children = loaded.rootNode.childNodes
            var names: [String] = []
            children.forEach { Self.collectNames($0, into: &names) }
            let elapsed = CFAbsoluteTimeGetCurrent() - started

            DispatchQueue.main.async {
                children.forEach { self.gesture.addChildNode($0) }
                self.nodeNames = names
                self.loadSeconds = elapsed
                self.isLoaded = true
                self.frameCamera()
                self.loadState = .ready
                self.playWaiting()
                self.startGyro()
            }
        }
    }

    private static func collectNames(_ node: SCNNode, into names: inout [String]) {
        if let n = node.name, !n.isEmpty { names.append(n) }
        node.childNodes.forEach { collectNames($0, into: &names) }
    }

    // MARK: 자세 · 프레이밍

    private func applyOrientation() {
        orient.eulerAngles = SCNVector3(
            Float(pitchDegrees * .pi / 180),
            Float(yawDegrees * .pi / 180),
            Float(rollDegrees * .pi / 180)
        )
    }

    func setOrientation(pitch: Double, yaw: Double, roll: Double) {
        pitchDegrees = pitch
        yawDegrees = yaw
        rollDegrees = roll
        applyOrientation()
        frameCamera()
    }

    func setCameraDistance(_ value: Float) {
        cameraDistance = value
        frameCamera()
    }

    /// 모델 크기·중심을 몰라도 화면에 맞게 잡아준다
    func frameCamera() {
        guard isLoaded else { return }
        orient.position = SCNVector3Zero

        let (minV, maxV) = petPivot.boundingBox
        let size = SCNVector3(maxV.x - minV.x, maxV.y - minV.y, maxV.z - minV.z)
        let radius = max(size.x, max(size.y, size.z)) / 2
        guard radius > 0 else { return }

        // 바운딩 박스 중심을 원점으로
        orient.position = SCNVector3(-(maxV.x + minV.x) / 2,
                                     -(maxV.y + minV.y) / 2,
                                     -(maxV.z + minV.z) / 2)

        cameraNode.position = SCNVector3(0, 0, radius * cameraDistance)
        cameraNode.camera?.zNear = Double(radius) * 0.01
        cameraNode.camera?.zFar = Double(radius) * 100
    }

    // MARK: 부위 찾기

    /// usdz 임포트 과정에서 이름에 접두사가 붙는 경우가 있어 부분 일치로 찾는다.
    func node(containing key: String) -> SCNNode? {
        Self.search(gesture, key: key.lowercased())
    }

    private static func search(_ node: SCNNode, key: String) -> SCNNode? {
        if let n = node.name?.lowercased(), n.contains(key) { return node }
        for child in node.childNodes {
            if let found = search(child, key: key) { return found }
        }
        return nil
    }

    // MARK: 시선 — 폰을 기울이면 따라온다

    private func startGyro() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            let yaw = Float(data.attitude.roll) * 0.35
            let pitch = Float(data.attitude.pitch + .pi / 2) * 0.25
            self.petPivot.eulerAngles = SCNVector3(-pitch, yaw + self.manualYaw, 0)
        }
    }

    func setGyro(_ on: Bool) {
        if on {
            startGyro()
        } else {
            motion.stopDeviceMotionUpdates()
            petPivot.eulerAngles = SCNVector3(0, manualYaw, 0)
        }
    }

    // MARK: 동작

    /// 대기 — 숨 쉬듯 미세하게. "지금 나를 보고 있다"의 최소 조건.
    func playWaiting() {
        petPivot.removeAction(forKey: "breathe")
        let up = SCNAction.scale(by: 1.015, duration: 1.4)
        let down = SCNAction.scale(by: 1 / 1.015, duration: 1.4)
        up.timingMode = .easeInEaseOut
        down.timingMode = .easeInEaseOut
        petPivot.runAction(.repeatForever(.sequence([up, down])), forKey: "breathe")
    }

    /// 고민 — 고개 갸웃 + 귀. 관절 없이 만들 수 있는 몇 안 되는 진짜 표현.
    func playThinking(duration: Double) {
        gesture.runAction(.sequence([
            .rotateBy(x: 0, y: 0, z: 0.18, duration: duration * 0.4),
            .rotateBy(x: 0, y: 0, z: -0.36, duration: duration * 0.4),
            .rotateBy(x: 0, y: 0, z: 0.18, duration: duration * 0.2)
        ]))
        for key in ["ear_l", "ear_r"] {
            guard let ear = node(containing: key) else { continue }
            ear.runAction(.sequence([
                .rotateBy(x: 0.3, y: 0, z: 0, duration: duration * 0.5),
                .rotateBy(x: -0.3, y: 0, z: 0, duration: duration * 0.5)
            ]))
        }
    }

    /// 손 내밀기 — Arm_R 회전. 피벗이 어깨에 없으면 어색하게 돈다(점검 대상).
    func playPaw(half: Bool = false) {
        guard let arm = node(containing: "arm_r") else { return }
        let angle: CGFloat = half ? -0.35 : -0.9
        arm.runAction(.sequence([
            .rotateBy(x: angle, y: 0, z: 0, duration: 0.35),
            .wait(duration: half ? 0.15 : 0.7),
            .rotateBy(x: -angle, y: 0, z: 0, duration: 0.35)
        ]))
    }

    /// 다가오기 — 관절이 필요 없는 유일하게 확실한 동작.
    func playApproach(half: Bool = false) {
        let dz = CGFloat(cameraNode.position.z * (half ? 0.15 : 0.45))
        petPivot.runAction(.sequence([
            .moveBy(x: 0, y: 0, z: dz, duration: half ? 0.3 : 0.6),
            .wait(duration: half ? 0.1 : 0.6),
            .moveBy(x: 0, y: 0, z: -dz, duration: 0.5)
        ]))
    }

    /// 윙크 — 눈꺼풀 노드를 내린다. 없으면 눈을 눌러서 대체한다.
    func playWink(half: Bool = false) {
        let duration = half ? 0.15 : 0.3
        if let lid = node(containing: "lid") {
            lid.runAction(.sequence([
                .scale(to: 0.05, duration: duration),
                .wait(duration: half ? 0.1 : 0.5),
                .scale(to: 1, duration: duration)
            ]))
        } else if let eye = node(containing: "eye") {
            eye.runAction(.sequence([
                .scale(to: 0.1, duration: duration),
                .wait(duration: half ? 0.1 : 0.5),
                .scale(to: 1, duration: duration)
            ]))
        }
    }

    /// 반응 — 행동이 아닌 반응. 갸웃 + 뒷걸음.
    func playReaction() {
        let back = CGFloat(-cameraNode.position.z * 0.12)
        petPivot.runAction(.sequence([
            .moveBy(x: 0, y: 0, z: back, duration: 0.35),
            .wait(duration: 0.2),
            .moveBy(x: 0, y: 0, z: -back, duration: 0.4)
        ]))
        gesture.runAction(.sequence([
            .rotateBy(x: 0, y: 0, z: 0.2, duration: 0.25),
            .wait(duration: 0.3),
            .rotateBy(x: 0, y: 0, z: -0.2, duration: 0.25)
        ]))
    }

    func play(_ action: TrainingAction, half: Bool = false) {
        switch action {
        case .paw:            playPaw(half: half)
        case .comeWhenCalled: playApproach(half: half)
        case .wink:           playWink(half: half)
        default:              playReaction()
        }
    }

    /// 점검용 — 부위를 직접 돌려본다
    func rotate(partKey: String, radians: Float) {
        node(containing: partKey)?.eulerAngles.x = radians
    }
}


// MARK: - 씬 표시

private struct PetSceneView: UIViewRepresentable {
    let petScene: PetScene
    var onTapNode: ((String) -> Void)?

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = petScene.scene
        view.pointOfView = petScene.cameraNode
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        view.isUserInteractionEnabled = true

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.onTapNode = onTapNode
    }

    func makeCoordinator() -> Coordinator { Coordinator(onTapNode: onTapNode) }

    final class Coordinator: NSObject {
        var onTapNode: ((String) -> Void)?
        init(onTapNode: ((String) -> Void)?) { self.onTapNode = onTapNode }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let point = gesture.location(in: view)
            guard let hit = view.hitTest(point, options: nil).first else { return }
            onTapNode?(hit.node.name ?? "")
        }
    }
}


// MARK: - 진입점 · 화면 전환

enum TrainingPhase: Equatable {
    case dictionary
    case guidance(TrainingAction)
    case session(TrainingAction)
    case success(TrainingAction, attempts: Int)
}

struct TrainingView: View {
    @StateObject private var settings = TrainingSettings()
    @StateObject private var store = TrainingStore()
    @StateObject private var petScene = PetScene()

    @State private var phase: TrainingPhase = .dictionary
    @State private var showsSettings = false
    @State private var backgroundImage: UIImage?

    var body: some View {
        content
            .environmentObject(settings)
            .environmentObject(store)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(phase == .dictionary ? .large : .inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .tint(.black)
                }
            }
            .sheet(isPresented: $showsSettings) {
                SettingsPanel(petScene: petScene, backgroundImage: $backgroundImage)
                    .environmentObject(settings)
                    .environmentObject(store)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .dictionary:
            DictionaryScreen { action in
                // 오버레이 모드에서는 가이드 화면을 건너뛰고 훈련 화면 위에 띄운다
                phase = settings.guideMode == .separate ? .guidance(action) : .session(action)
            }

        case .guidance(let action):
            GuidanceScreen(action: action) {
                phase = .session(action)
            } onBack: {
                phase = .dictionary
            }

        case .session(let action):
            SessionScreen(action: action,
                          petScene: petScene,
                          backgroundImage: backgroundImage) { attempts, seconds in
                store.finish(action: action, attempts: attempts, seconds: seconds, succeeded: true)
                phase = .success(action, attempts: attempts)
            } onQuit: { attempts, seconds in
                if attempts > 0 {
                    store.finish(action: action, attempts: attempts, seconds: seconds, succeeded: false)
                }
                phase = .dictionary
            }

        case .success(let action, let attempts):
            SuccessScreen(action: action, attempts: attempts, petScene: petScene) {
                phase = .dictionary
            } onRetry: {
                phase = .session(action)
            }
        }
    }

    private var navigationTitle: String {
        switch phase {
        case .dictionary:            return "훈련 사전"
        case .guidance(let a):       return a.title
        case .session(let a):        return a.title
        case .success(let a, _):     return a.title
        }
    }
}


// MARK: - 훈련 사전

private struct DictionaryScreen: View {
    @EnvironmentObject private var settings: TrainingSettings
    var onSelect: (TrainingAction) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            switch settings.layout {
            case .grid:
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(TrainingAction.allCases) { action in
                        DictionaryCell(action: action, isGrid: true, onSelect: onSelect)
                    }
                }
                .padding(20)

            case .list:
                LazyVStack(spacing: 0) {
                    ForEach(TrainingAction.allCases) { action in
                        DictionaryCell(action: action, isGrid: false, onSelect: onSelect)
                        if action != TrainingAction.allCases.last {
                            Divider().padding(.leading, 20)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}


private struct DictionaryCell: View {
    let action: TrainingAction
    let isGrid: Bool
    var onSelect: (TrainingAction) -> Void

    @EnvironmentObject private var settings: TrainingSettings
    @EnvironmentObject private var store: TrainingStore

    var body: some View {
        Group {
            if action.isTrainable {
                Button { onSelect(action) } label: { body_ }
                    .buttonStyle(.plain)
            } else {
                body_   // 4번 이하는 탭 불가. 회색 텍스트만.
            }
        }
    }

    private var body_: some View {
        Group { if isGrid { gridBody } else { listBody } }
    }

    private var gridBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            if settings.itemStyle == .petAndTitle {
                PetThumbnail(isDimmed: !action.isTrainable)
            }
            Text(action.title)
                .font(.headline)
                .foregroundStyle(action.isTrainable ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let line = recordLine {
                Text(line).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if settings.showsTogetherColumn && action.isTrainable {
                TogetherRow(progress: store.record(for: action))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity,
               minHeight: settings.itemStyle == .petAndTitle ? 190 : 120,
               alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.08), lineWidth: 1) }
    }

    private var listBody: some View {
        HStack(alignment: .center, spacing: 14) {
            if settings.itemStyle == .petAndTitle {
                PetThumbnail(isDimmed: !action.isTrainable).frame(width: 52, height: 52)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(action.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(action.isTrainable ? Color.primary : Color.secondary)
                if let line = recordLine {
                    Text(line).font(.caption).foregroundStyle(.secondary)
                }
                if settings.showsTogetherColumn && action.isTrainable {
                    TogetherRow(progress: store.record(for: action))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    /// 넣어도 되는 것: 시작한 날짜 / 함께한 횟수(분모 없이) / 누적 시간
    /// 넣지 않는 것: 분모, 진행률, 최근성
    private var recordLine: String? {
        guard action.isTrainable else { return nil }
        let p = store.record(for: action)
        guard p.hasRecord else { return "아직 해본 적 없어요" }

        var parts: [String] = []
        if settings.showsStartDate, let started = p.startedOn {
            parts.append(Self.dateFormatter.string(from: started) + "부터")
        }
        switch settings.recordStyle {
        case .count: parts.append("\(p.attemptCount)번 함께함")
        case .time:  parts.append("\(max(1, p.trainedSeconds / 60))분 함께함")
        case .both:  parts.append("\(p.attemptCount)번 · \(max(1, p.trainedSeconds / 60))분 함께함")
        }
        return parts.joined(separator: " · ")
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일"
        return f
    }()
}


/// 앱 ○ / 함께 ─
/// '함께' 칸이 비어 있는 것 자체가 "iOS만으로 완결되지 않는다"를 만든다.
private struct TogetherRow: View {
    let progress: TrainingProgress
    var body: some View {
        HStack(spacing: 12) {
            label("앱", done: progress.learnedInApp)
            label("함께", done: progress.learnedTogether)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
    private func label(_ title: String, done: Bool) -> some View {
        HStack(spacing: 4) { Text(title); Text(done ? "○" : "─") }
    }
}

/// 양파카 썸네일 자리 — 나중에 렌더 이미지로 교체
private struct PetThumbnail: View {
    var isDimmed: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Color.black.opacity(isDimmed ? 0.04 : 0.08))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Text("양파카").font(.caption2).foregroundStyle(.secondary)
                    .opacity(isDimmed ? 0.5 : 1)
            }
    }
}


// MARK: - 가이드 (채택안 C · 한 문장형)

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
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.black, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 24)
                Button("사전으로", action: onBack)
                    .font(.subheadline)
                    .tint(.secondary)
                    .padding(.bottom, 20)
            }
        }
    }
}


// MARK: - 훈련 중

private struct SessionScreen: View {
    let action: TrainingAction
    @ObservedObject var petScene: PetScene
    let backgroundImage: UIImage?
    var onSuccess: (Int, Int) -> Void
    var onQuit: (Int, Int) -> Void

    @EnvironmentObject private var settings: TrainingSettings

    @State private var attempt = 0
    @State private var isJudging = false
    @State private var failureText: String?
    @State private var startedAt = Date()
    @State private var showsOverlayGuide = true

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                Spacer()
                petStage
                Spacer()
                statusArea
                inputArea
            }
            .padding(.bottom, 24)

            if settings.guideMode == .overlay && showsOverlayGuide {
                overlayGuide
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("사전으로") { quit() }.tint(.secondary)
            }
        }
        .onAppear {
            startedAt = Date()
            petScene.setGyro(settings.gyroLook)
        }
    }

    // MARK: 배경 — 공간 축

    @ViewBuilder
    private var background: some View {
        switch settings.space {
        case .inApp:
            Color.white.ignoresSafeArea()
        case .photo:
            if let image = backgroundImage {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .ignoresSafeArea()
            } else {
                ZStack {
                    Color.white.ignoresSafeArea()
                    VStack(spacing: 8) {
                        Text("사진 배경이 없습니다").font(.footnote)
                        Text("설정에서 사진을 골라주세요")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.top, 80)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
    }

    // MARK: 양파카

    @ViewBuilder
    private var petStage: some View {
        Group {
            if settings.usesPlaceholderPet {
                PlaceholderPet()
            } else {
                switch petScene.loadState {
                case .loading:
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("양파카를 부르는 중").font(.caption).foregroundStyle(.secondary)
                    }
                case .failed(let message):
                    VStack(spacing: 8) {
                        Text(message).font(.footnote)
                        Text("설정에서 대체 도형으로 바꿀 수 있어요")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                case .ready:
                    PetSceneView(petScene: petScene) { nodeName in
                        guard settings.input == .bodyTap else { return }
                        // 해당 부위를 눌렀을 때만 시도로 인정
                        if nodeName.lowercased().contains(action.tapTargetKey.lowercased()) {
                            attemptTraining()
                        }
                    }
                }
            }
        }
        .frame(height: 380)
    }

    // MARK: 시도 횟수 · 실패 문구

    @ViewBuilder
    private var statusArea: some View {
        VStack(spacing: 12) {
            if let failureText {
                Text(failureText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }

            // 분모를 붙이지 않는다. 진행률로 읽히면 퀘스트가 된다.
            switch settings.attemptDisplay {
            case .text:
                if attempt > 0 {
                    Text("\(attempt)번째 시도").font(.footnote).foregroundStyle(.secondary)
                }
            case .dots:
                if attempt > 0 {
                    HStack(spacing: 6) {
                        ForEach(0..<attempt, id: \.self) { _ in
                            Circle().fill(Color.secondary.opacity(0.5))
                                .frame(width: 6, height: 6)
                        }
                    }
                }
            case .hidden:
                EmptyView()
            }
        }
        .frame(height: 70)
        .animation(.easeInOut(duration: 0.2), value: failureText)
    }

    // MARK: 입력 축

    @ViewBuilder
    private var inputArea: some View {
        switch settings.input {
        case .button:
            Button { attemptTraining() } label: {
                Text("훈련하기")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(isJudging ? .gray : .black,
                                in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(isJudging)
            .padding(.horizontal, 24)

        case .bodyTap:
            Text(bodyTapHint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.vertical, 18)
        }
    }

    private var bodyTapHint: String {
        switch action {
        case .paw:            return "양파카의 앞발을 만져보세요"
        case .comeWhenCalled: return "양파카를 만져보세요"
        case .wink:           return "양파카의 눈을 만져보세요"
        default:              return "양파카를 만져보세요"
        }
    }

    private var overlayGuide: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 28) {
                Text(action.guideText)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Button("알겠어요") {
                    withAnimation { showsOverlayGuide = false }
                }
                .font(.headline)
                .tint(.white)
            }
        }
        .transition(.opacity)
    }

    // MARK: 판정

    private func attemptTraining() {
        guard !isJudging else { return }
        isJudging = true
        attempt += 1
        failureText = nil

        let thisAttempt = attempt
        let delay = settings.pauseSeconds

        if settings.pauseStyle == .thinking && !settings.usesPlaceholderPet {
            petScene.playThinking(duration: delay)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            // 확률 점증 — 20% → 40% → 60%
            let succeeded = Double.random(in: 0...1) < settings.probability(forAttempt: thisAttempt)

            if succeeded {
                if !settings.usesPlaceholderPet { petScene.play(action) }
                if settings.successHaptic {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                let seconds = Int(Date().timeIntervalSince(startedAt))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    onSuccess(thisAttempt, seconds)
                }
            } else {
                showWrong(attempt: thisAttempt)
                isJudging = false
            }
        }
    }

    /// 오답 축 — 무반응은 고장이고, 엉뚱한 행동은 오해다. 오해는 마음이 있다는 뜻이다.
    private func showWrong(attempt n: Int) {
        guard !settings.usesPlaceholderPet else {
            failureText = settings.failureText(forAttempt: n)
            return
        }

        switch settings.wrongStyle {
        case .otherAction:
            petScene.play(otherAction())
        case .halfAction:
            petScene.play(otherAction(), half: true)
        case .reaction:
            petScene.playReaction()
        case .actionWithText:
            petScene.play(otherAction())
            failureText = settings.failureText(forAttempt: n)
        }

        if settings.wrongStyle != .actionWithText {
            failureText = settings.failureText(forAttempt: n)
        }
    }

    /// 가르치는 것 말고 다른 두 행동 중 하나
    private func otherAction() -> TrainingAction {
        TrainingAction.trainable.filter { $0 != action }.randomElement() ?? .wink
    }

    private func quit() {
        onQuit(attempt, Int(Date().timeIntervalSince(startedAt)))
    }
}


private struct PlaceholderPet: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(Color.black.opacity(0.08))
            .frame(width: 220, height: 220)
            .overlay { Text("양파카").foregroundStyle(.secondary) }
    }
}


// MARK: - 성공

private struct SuccessScreen: View {
    let action: TrainingAction
    let attempts: Int
    @ObservedObject var petScene: PetScene
    var onDictionary: () -> Void
    var onRetry: () -> Void

    @EnvironmentObject private var settings: TrainingSettings

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer()
                Group {
                    if settings.usesPlaceholderPet || petScene.loadState != .ready {
                        PlaceholderPet()
                    } else {
                        PetSceneView(petScene: petScene)
                    }
                }
                .frame(height: 340)

                if settings.successShowsText {
                    VStack(spacing: 6) {
                        Text("앱에서는 할 수 있게 됐어요")
                        Text("직접 만나서도 할 수 있는지 볼까요?")
                    }
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                }

                Text("\(attempts)번 만에 됐어요")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 14)

                Spacer()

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
            if !settings.usesPlaceholderPet { petScene.play(action) }
        }
    }
}


// MARK: - 설정 패널

private struct SettingsPanel: View {
    @ObservedObject var petScene: PetScene
    @Binding var backgroundImage: UIImage?

    @EnvironmentObject private var settings: TrainingSettings
    @EnvironmentObject private var store: TrainingStore
    @Environment(\.dismiss) private var dismiss

    @State private var photoItem: PhotosPickerItem?
    @State private var armAngle: Float = 0
    @State private var showsNodeNames = false

    var body: some View {
        NavigationStack {
            Form {
                Section("사전") {
                    picker("레이아웃", $settings.layout, DictionaryLayout.allCases)
                    picker("항목 표시", $settings.itemStyle, DictionaryItemStyle.allCases)
                    picker("기록 형태", $settings.recordStyle, RecordStyle.allCases)
                    Toggle("시작 날짜 표시", isOn: $settings.showsStartDate)
                    Toggle("앱 / 함께 칸 표시", isOn: $settings.showsTogetherColumn)
                }

                Section("가이드") {
                    picker("진입 방식", $settings.guideMode, GuideMode.allCases)
                }

                Section("훈련 중") {
                    picker("공간", $settings.space, StageSpace.allCases)
                    if settings.space == .photo {
                        PhotosPicker("배경 사진 고르기", selection: $photoItem, matching: .images)
                    }
                    picker("입력", $settings.input, InputMode.allCases)
                    picker("뜸", $settings.pauseStyle, PauseStyle.allCases)
                    HStack {
                        Text("뜸 길이")
                        Slider(value: $settings.pauseSeconds, in: 0...2, step: 0.1)
                        Text(String(format: "%.1f초", settings.pauseSeconds))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    picker("오답", $settings.wrongStyle, WrongStyle.allCases)
                    picker("시도 표시", $settings.attemptDisplay, AttemptDisplay.allCases)
                }

                Section("성공 표현") {
                    Toggle("문구", isOn: $settings.successShowsText)
                    Toggle("햅틱", isOn: $settings.successHaptic)
                }

                Section {
                    probRow("1~2회", $settings.probEarly)
                    probRow("3~4회", $settings.probMid)
                    probRow("5회~", $settings.probLate)
                } header: {
                    Text("성공 확률 (점증)")
                } footer: {
                    Text("낮출수록 중기·후기 실패 문구가 더 자주 보입니다")
                }

                Section {
                    Toggle("대체 도형으로 보기", isOn: $settings.usesPlaceholderPet)
                    Toggle("기울이면 시선 따라오기", isOn: $settings.gyroLook)
                        .onChange(of: settings.gyroLook) { _, on in petScene.setGyro(on) }
                } header: {
                    Text("양파카")
                }

                Section {
                    angleRow("앞뒤 (Pitch)", $settings.modelPitch)
                    angleRow("좌우 (Yaw)", $settings.modelYaw)
                    angleRow("기울기 (Roll)", $settings.modelRoll)

                    HStack {
                        Text("카메라 거리")
                        Slider(value: $settings.cameraDistance, in: 1.5...6)
                            .onChange(of: settings.cameraDistance) { _, v in
                                petScene.setCameraDistance(Float(v))
                            }
                        Text(String(format: "%.1f", settings.cameraDistance))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }

                    // 자주 쓰는 후보를 한 번에
                    HStack(spacing: 8) {
                        presetButton("정면 A", -90, 0, 0)
                        presetButton("정면 B", -90, 180, 0)
                        presetButton("보정 없음", 0, 0, 0)
                        presetButton("+90", 90, 0, 0)
                    }
                    .buttonStyle(.borderless)

                    LabeledContent("현재 값",
                                   value: String(format: "P %.0f · Y %.0f · R %.0f",
                                                 settings.modelPitch,
                                                 settings.modelYaw,
                                                 settings.modelRoll))
                } header: {
                    Text("모델 자세")
                } footer: {
                    Text("정면이 나오는 값을 찾으면 알려주세요. 코드 기본값으로 넣어두겠습니다.")
                }

                Section("모델 점검") {
                    LabeledContent("로딩 상태", value: loadStateText)
                    LabeledContent("로딩 시간",
                                   value: String(format: "%.2f초", petScene.loadSeconds))
                    LabeledContent("부위 개수", value: "\(petScene.nodeNames.count)")

                    Button("부위 이름 보기") { showsNodeNames.toggle() }
                    if showsNodeNames {
                        Text(petScene.nodeNames.joined(separator: ", "))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("Arm_R 회전")
                        Slider(value: $armAngle, in: -1.5...1.5)
                            .onChange(of: armAngle) { _, v in
                                petScene.rotate(partKey: "arm_r", radians: v)
                            }
                    }
                    Button("손 내밀기 재생")   { petScene.playPaw() }
                    Button("다가오기 재생")     { petScene.playApproach() }
                    Button("윙크 재생")        { petScene.playWink() }
                    Button("고민 동작 재생")    { petScene.playThinking(duration: 0.8) }
                }

                Section("기록 데이터") {
                    Button("시연용 기록 넣기") { store.seed() }
                    Button("기록 비우기 (첫 진입 상태)") { store.clear() }
                        .foregroundStyle(.red)
                }

                Section("현재 조합") {
                    Text(settings.summary)
                        .font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("비교 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        backgroundImage = image
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var loadStateText: String {
        switch petScene.loadState {
        case .loading:        return "불러오는 중"
        case .ready:          return "준비됨"
        case .failed(let m):  return m
        }
    }

    private func picker<T: Hashable & Identifiable>(
        _ title: String, _ selection: Binding<T>, _ values: [T]
    ) -> some View where T: RawRepresentable, T.RawValue == String {
        Picker(title, selection: selection) {
            ForEach(values) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private func angleRow(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title).frame(width: 110, alignment: .leading).font(.subheadline)
            Slider(value: value, in: -180...180, step: 5)
                .onChange(of: value.wrappedValue) { _, _ in applyOrientation() }
            Text("\(Int(value.wrappedValue))°")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func presetButton(_ title: String, _ p: Double, _ y: Double, _ r: Double) -> some View {
        Button(title) {
            settings.modelPitch = p
            settings.modelYaw = y
            settings.modelRoll = r
            applyOrientation()
        }
        .font(.caption)
    }

    private func applyOrientation() {
        petScene.setOrientation(pitch: settings.modelPitch,
                                yaw: settings.modelYaw,
                                roll: settings.modelRoll)
    }

    private func probRow(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title).frame(width: 60, alignment: .leading)
            Slider(value: value, in: 0...1, step: 0.05)
            Text("\(Int(value.wrappedValue * 100))%")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }
}


#Preview {
    NavigationStack { TrainingView() }
}
