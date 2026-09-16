import AVFoundation
import Combine
import SwiftUI
import UIKit

private enum GamePalette {
    static let skyTop = Color(red: 0.55, green: 0.84, blue: 0.94)
    static let skyBottom = Color(red: 0.84, green: 0.95, blue: 0.86)
    static let cream = Color(red: 1.00, green: 0.97, blue: 0.82)
    static let creamHighlight = Color(red: 1.00, green: 0.99, blue: 0.91)
    static let leaf = Color(red: 0.31, green: 0.62, blue: 0.34)
    static let deepLeaf = Color(red: 0.18, green: 0.38, blue: 0.25)
    static let yellow = Color(red: 0.99, green: 0.82, blue: 0.34)
    static let coral = Color(red: 0.94, green: 0.48, blue: 0.35)
    static let aqua = Color(red: 0.22, green: 0.72, blue: 0.69)
    static let ink = Color(red: 0.18, green: 0.26, blue: 0.20)
}

private enum PetPhase: Equatable {
    case idle
    case noticing
    case approaching
    case close
    case delighted
    case returning
    case attention
    case showing

    var message: String {
        switch self {
        case .idle:
            "혼자 풀밭을 구경하고 있어요"
        case .noticing:
            "어? 내 이름을 들었어요"
        case .approaching:
            "당신에게 달려가는 중이에요"
        case .close:
            "가까이 왔어요. 천천히 쓰다듬어 주세요"
        case .delighted:
            "기분이 좋은가 봐요"
        case .returning:
            "다시 자기 시간을 보내러 가요"
        case .attention:
            "오소가 보여주고 싶은 것이 있대요"
        case .showing:
            "봐줘서 무척 신난 것 같아요"
        }
    }

    var showsLiveIndicator: Bool {
        self == .idle || self == .returning
    }
}

private struct PastureWaypoint {
    let position: CGSize
    let scale: CGFloat
    let activity: String
}

private enum AffinityStage: Int, CaseIterable {
    case curious
    case familiar
    case comfortable
    case bestFriend

    init(points: Int, relationshipLevel: IntimacyLevel) {
        switch relationshipLevel {
        case .level1:
            self = points < IntimacyLevel.level2.requiredXP / 2 ? .curious : .familiar
        case .level2:
            self = .comfortable
        case .level3:
            self = .bestFriend
        }
    }

    var title: String {
        switch self {
        case .curious:
            "서로 알아가는 중"
        case .familiar:
            "익숙한 사이"
        case .comfortable:
            "편안한 사이"
        case .bestFriend:
            "서로의 단짝"
        }
    }

    var symbol: String {
        switch self {
        case .curious: "leaf.fill"
        case .familiar: "pawprint.fill"
        case .comfortable: "heart.fill"
        case .bestFriend: "sparkles"
        }
    }

    var description: String {
        switch self {
        case .curious:
            "오소가 아직 조심스럽지만 당신의 목소리에 관심을 보여요."
        case .familiar:
            "오소가 목소리를 알아듣고 전보다 빠르게 반응해요."
        case .comfortable:
            "당신 앞에서 마음 놓고 놀며 먼저 관심을 표현해요."
        case .bestFriend:
            "오소가 누구보다 당신을 믿고 가장 가까이 다가와요."
        }
    }

    var nextBehavior: String {
        switch self {
        case .curious:
            "조금 더 함께하면 부름에 더 빨리 반응해요"
        case .familiar:
            "조금 더 함께하면 먼저 다가오는 일이 많아져요"
        case .comfortable:
            "조금 더 함께하면 가장 편안한 모습을 보여줘요"
        case .bestFriend:
            "오소가 당신에게 가장 편안한 모습을 보여주고 있어요"
        }
    }

    var noticeDelay: Int {
        switch self {
        case .curious: 450
        case .familiar: 350
        case .comfortable: 240
        case .bestFriend: 140
        }
    }

    var approachDuration: Double {
        switch self {
        case .curious: 1.35
        case .familiar: 1.15
        case .comfortable: 0.95
        case .bestFriend: 0.78
        }
    }

    func progress(points: Int) -> Double {
        let bounds: (lower: Int, upper: Int)

        switch self {
        case .curious:
            bounds = (0, IntimacyLevel.level2.requiredXP / 2)
        case .familiar:
            bounds = (IntimacyLevel.level2.requiredXP / 2, IntimacyLevel.level2.requiredXP)
        case .comfortable:
            bounds = (IntimacyLevel.level2.requiredXP, IntimacyLevel.level3.requiredXP)
        case .bestFriend:
            return 1
        }

        return Double(points - bounds.lower) / Double(bounds.upper - bounds.lower)
    }
}

struct HomeCamView: View {
    private let pastureAngleCount = 8
    private let rotationPointsPerAngle: CGFloat = 42
    private let minimumSceneZoom: CGFloat = 0.56
    private let maximumSceneZoom: CGFloat = 2.2
    private let idlePosition = CGSize(width: 0.14, height: -0.08)
    private let pastureWaypoints = [
        PastureWaypoint(
            position: CGSize(width: 0.14, height: -0.08),
            scale: 0.62,
            activity: "물가 근처를 천천히 구경하고 있어요"
        ),
        PastureWaypoint(
            position: CGSize(width: -0.15, height: -0.07),
            scale: 0.56,
            activity: "오두막 주변을 산책하고 있어요"
        ),
        PastureWaypoint(
            position: CGSize(width: -0.04, height: 0.02),
            scale: 0.63,
            activity: "풀 냄새를 맡으며 돌아다니고 있어요"
        ),
        PastureWaypoint(
            position: CGSize(width: 0.13, height: 0.03),
            scale: 0.66,
            activity: "나무 아래에서 놀 곳을 찾고 있어요"
        ),
        PastureWaypoint(
            position: CGSize(width: -0.10, height: 0.10),
            scale: 0.70,
            activity: "바구니에 뭐가 있는지 궁금한가 봐요"
        ),
        PastureWaypoint(
            position: CGSize(width: 0.03, height: -0.13),
            scale: 0.53,
            activity: "목장 안쪽까지 혼자 탐험하고 있어요"
        )
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var intimacyManager: IntimacyManager
    @EnvironmentObject private var trainingManager: TrainingManager
    @ObservedObject private var notificationCoordinator = PetNotificationCoordinator.shared

    @AppStorage("oso.timesCalled") private var timesCalled = 0
    @AppStorage("oso.timesPetted") private var timesPetted = 0
    @AppStorage("oso.requestsAnswered") private var requestsAnswered = 0

    @State private var phase: PetPhase = .idle
    @State private var petScale: CGFloat = 0.62
    @State private var petPosition = CGSize(width: 0.14, height: -0.08)
    @State private var petRotation: Double = -2
    @State private var petBounce: CGFloat = 0
    @State private var breathing = false
    @State private var dragDistance: CGFloat = 0
    @State private var previousDragTranslation = CGSize.zero
    @State private var flowTask: Task<Void, Never>?
    @State private var roamingTask: Task<Void, Never>?
    @State private var waypointIndex = 0
    @State private var idleActivity = "물가 근처를 천천히 구경하고 있어요"
    @State private var activeScenario: LookAtMeScenario?
    @State private var activeEventAnimationName: String?
    @State private var pastureAngleIndex = 0
    @State private var sceneZoom: CGFloat = 1
    @GestureState private var rotationDragTranslation: CGFloat = 0
    @GestureState private var pinchMagnification: CGFloat = 1
    @State private var showsAffinitySheet = false
    @State private var showsLookAtMeMenu = false
    @State private var showsNotificationAlert = false
    @State private var notificationAlertTitle = ""
    @State private var notificationAlertMessage = ""
    @State private var affinityPulse = 0
    @State private var isButtPatTraining = false
    @State private var buttPatStrokeCount = 0
    @State private var buttPatStrokeStartedAt: Date?
    @State private var buttPatPreviousStrokeLocation: CGPoint?
    @State private var buttPatStrokeTravel: CGFloat = 0
    @State private var buttPatStrokeIsOnPet = false
    @State private var buttPatGuidance = "오소가 가까이 오면 궁디를 천천히 쓸어주세요"
    @State private var buttPatSessionCompleted = false
    @State private var buttPatResult: ButtPatResult?

    var body: some View {
        ZStack {
            pastureScene
                .ignoresSafeArea()

            fullScreenReadabilityGradient
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                header

                HStack(alignment: .top) {
                    liveBadge
                    Spacer(minLength: 0)
                    sceneControls
                }
                .padding(.top, 14)

                Spacer(minLength: 16)

                sceneHintOverlay
                    .padding(.bottom, 12)

                VStack(spacing: 9) {
                    status
                    primaryAction
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)

            if showsLookAtMeMenu {
                lookAtMeMenuOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .zIndex(10)
            }
        }
        .fontDesign(.rounded)
        .animation(.spring(duration: 0.34, bounce: 0.22), value: showsLookAtMeMenu)
        .onAppear {
            startBreathing()
            startRoaming()
        }
        .onDisappear {
            flowTask?.cancel()
            roamingTask?.cancel()
        }
        .onReceive(notificationCoordinator.$pendingScenario.compactMap { $0 }) { scenario in
            beginLookAtMe(scenario)
            notificationCoordinator.consumePendingScenario()
        }
        .sheet(isPresented: $showsAffinitySheet) {
            AffinitySheet(
                stage: affinityStage,
                progress: affinityStage.progress(points: intimacyManager.intimacyXP),
                timesCalled: timesCalled,
                timesPetted: timesPetted,
                requestsAnswered: requestsAnswered
            )
        }
        .alert(notificationAlertTitle, isPresented: $showsNotificationAlert) {
            Button("확인", role: .cancel) { }
        } message: {
            Text(notificationAlertMessage)
        }
    }

    private var fullScreenReadabilityGradient: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [.black.opacity(0.13), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 190)

            Spacer(minLength: 0)

            LinearGradient(
                colors: [.clear, GamePalette.deepLeaf.opacity(0.22)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 250)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(GamePalette.yellow)
                    .symbolEffect(.pulse, options: .repeat(.periodic(delay: 2.4)))

                VStack(alignment: .leading, spacing: 1) {
                    Text("오늘의 목장")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(GamePalette.ink)

                    Text("오소의 하루를 살짝 들여다봐요")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GamePalette.deepLeaf.opacity(0.72))
                }

                Spacer(minLength: 4)
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .background {
                UnevenRoundedRectangle(
                    cornerRadii: .init(
                        topLeading: 24,
                        bottomLeading: 20,
                        bottomTrailing: 27,
                        topTrailing: 18
                    ),
                    style: .continuous
                )
                .fill(GamePalette.cream)
                .shadow(color: GamePalette.deepLeaf.opacity(0.15), radius: 0, y: 4)
            }
            .overlay {
                UnevenRoundedRectangle(
                    cornerRadii: .init(
                        topLeading: 24,
                        bottomLeading: 20,
                        bottomTrailing: 27,
                        topTrailing: 18
                    ),
                    style: .continuous
                )
                .stroke(.white.opacity(0.75), lineWidth: 2)
            }

            Button(action: resetFlow) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 17, weight: .heavy))
                    .frame(width: 46, height: 46)
                    .background {
                        Circle()
                            .fill(GamePalette.cream)
                            .shadow(color: GamePalette.deepLeaf.opacity(0.18), radius: 0, y: 4)
                    }
                    .overlay { Circle().stroke(.white.opacity(0.85), lineWidth: 2) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(GamePalette.leaf)
            .accessibilityLabel("처음부터 다시 시작")
        }
    }

    private var pastureScene: some View {
        GeometryReader { proxy in
            ZStack {
                Color(red: 0.91, green: 0.90, blue: 0.87)

                ZStack {
                    Image("PastureAngle\(displayedPastureAngleIndex)")
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)

                    if let activeEventAnimationName, !reduceMotion {
                        PetEventVideoView(resourceName: activeEventAnimationName)
                            .id(activeEventAnimationName)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .transition(.opacity)
                            .accessibilityHidden(true)
                    } else {
                        petShadow(in: proxy.size)

                        Image("SheepAngle\(displayedSheepAngleIndex)")
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .scaleEffect(
                                petScale * (breathing && phase == .idle ? 1.025 : 1),
                                anchor: .center
                            )
                            .rotationEffect(.degrees(petRotation))
                            .offset(
                                x: petPosition.width * proxy.size.width,
                                y: petPosition.height * proxy.size.height + petBounce
                            )
                            .accessibilityLabel(
                                isButtPatTraining
                                    ? "궁디팡팡을 기다리는 오소"
                                    : "목장을 돌아다니는 오소"
                            )
                            .accessibilityHint(
                                isButtPatTraining
                                    ? "천천히 쓰다듬기 동작을 세 번 실행하면 교감이 완료됩니다"
                                    : ""
                            )
                            .accessibilityAction(named: "천천히 쓰다듬기") {
                                guard isButtPatTraining,
                                      phase == .close,
                                      !buttPatSessionCompleted else { return }
                                registerButtPatStroke()
                            }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(effectiveSceneZoom)
                .offset(y: overviewVerticalOffset)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(pettingGesture(in: proxy.size))
            .simultaneousGesture(pastureRotationGesture)
            .simultaneousGesture(pastureZoomGesture)
            .simultaneousGesture(
                TapGesture().onEnded {
                    guard phase == .close, !isButtPatTraining else { return }
                    reactToPetting()
                }
            )
        }
    }

    @ViewBuilder
    private var sceneHintOverlay: some View {
        if isButtPatTraining {
            buttPatTrainingHint
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if phase == .close {
            pettingHint
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if phase == .attention, let activeScenario {
            scenarioHint(activeScenario)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if phase == .idle {
            sceneGestureHint
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func petShadow(in size: CGSize) -> some View {
        Ellipse()
            .fill(.black.opacity(phase == .close || phase == .delighted ? 0.08 : 0.13))
            .frame(
                width: size.width * 0.16 * max(petScale, 0.75),
                height: size.height * 0.026 * max(petScale, 0.75)
            )
            .blur(radius: 5)
            .position(
                x: size.width * (0.50 + petPosition.width),
                y: size.height * (0.515 + petPosition.height) + petBounce
            )
            .animation(.easeInOut(duration: 0.2), value: petBounce)
    }

    private var liveBadge: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(phase.showsLiveIndicator ? GamePalette.leaf : GamePalette.coral)
                .frame(width: 9, height: 9)

            Text(phase.showsLiveIndicator ? "지금 목장" : "함께 있어요")
                .font(.caption.weight(.heavy))
        }
        .foregroundStyle(GamePalette.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            Capsule()
                .fill(GamePalette.cream.opacity(0.94))
                .shadow(color: GamePalette.deepLeaf.opacity(0.18), radius: 0, y: 3)
        }
        .overlay { Capsule().stroke(.white.opacity(0.8), lineWidth: 2) }
    }

    private var sceneControls: some View {
        VStack(spacing: 9) {
            Button {
                if isButtPatTraining {
                    finishButtPatTraining()
                } else {
                    beginButtPatTraining()
                }
            } label: {
                Image(systemName: isButtPatTraining ? "xmark" : "hand.draw.fill")
                    .foregroundStyle(isButtPatTraining ? GamePalette.coral : GamePalette.yellow)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(GamePalette.cream.opacity(0.96))
                            .shadow(color: GamePalette.deepLeaf.opacity(0.2), radius: 0, y: 3)
                    }
                    .overlay { Circle().stroke(.white.opacity(0.88), lineWidth: 2) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isButtPatTraining ? "궁디팡팡 그만하기" : "궁디팡팡 시작하기")

            Button {
                showsAffinitySheet = true
            } label: {
                Image(systemName: "heart.fill")
                    .symbolEffect(.bounce, value: affinityPulse)
                    .foregroundStyle(GamePalette.coral)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(GamePalette.cream.opacity(0.96))
                            .shadow(color: GamePalette.deepLeaf.opacity(0.2), radius: 0, y: 3)
                    }
                    .overlay { Circle().stroke(.white.opacity(0.88), lineWidth: 2) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("우리 사이: \(affinityStage.title)")

            Button {
                showsLookAtMeMenu = true
            } label: {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(GamePalette.aqua)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(GamePalette.cream.opacity(0.96))
                            .shadow(color: GamePalette.deepLeaf.opacity(0.2), radius: 0, y: 3)
                    }
                    .overlay { Circle().stroke(.white.opacity(0.88), lineWidth: 2) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("잠깐 봐줘 알림 테스트")

            Button(action: toggleSceneZoom) {
                Image(systemName: isShowingPastureOverview ? "plus.magnifyingglass" : "arrow.down.right.and.arrow.up.left")
                    .foregroundStyle(GamePalette.leaf)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(GamePalette.cream.opacity(0.96))
                            .shadow(color: GamePalette.deepLeaf.opacity(0.2), radius: 0, y: 3)
                    }
                    .overlay { Circle().stroke(.white.opacity(0.88), lineWidth: 2) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isShowingPastureOverview ? "목장을 가까이 보기" : "목장 전체를 한눈에 보기")
            .accessibilityValue(isShowingPastureOverview ? "전체 보기" : "가까이 보기")
        }
        .font(.system(size: 17, weight: .heavy))
    }

    private var pettingHint: some View {
        Label("화면을 쓰다듬거나 톡 눌러보세요", systemImage: "hand.draw.fill")
            .font(.footnote.weight(.bold))
            .foregroundStyle(GamePalette.ink)
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(GamePalette.cream.opacity(0.95), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.8), lineWidth: 2) }
    }

    private var buttPatTrainingHint: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < buttPatStrokeCount ? "heart.fill" : "heart")
                        .foregroundStyle(
                            index < buttPatStrokeCount
                                ? GamePalette.coral
                                : GamePalette.deepLeaf.opacity(0.32)
                        )
                        .contentTransition(.symbolEffect(.replace))
                }
            }

            Text(buttPatGuidance)
                .font(.footnote.weight(.bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(GamePalette.ink)
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 12)
        .background(GamePalette.cream.opacity(0.96), in: Capsule())
        .overlay { Capsule().stroke(.white.opacity(0.85), lineWidth: 2) }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("궁디팡팡 편안함 \(buttPatStrokeCount) / 3. \(buttPatGuidance)")
    }

    private var sceneGestureHint: some View {
        Label("좌우로 회전 · 두 손가락으로 확대", systemImage: "rotate.3d")
            .font(.footnote.weight(.bold))
            .foregroundStyle(GamePalette.ink)
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(GamePalette.cream.opacity(0.95), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.8), lineWidth: 2) }
            .allowsHitTesting(false)
    }

    private func scenarioHint(_ scenario: LookAtMeScenario) -> some View {
        Label(scenario.sceneMessage, systemImage: scenario.symbol)
            .font(.footnote.weight(.bold))
            .foregroundStyle(GamePalette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(GamePalette.cream.opacity(0.95), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.8), lineWidth: 2) }
    }

    private var status: some View {
        HStack(spacing: 10) {
            Image(systemName: statusSymbol)
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(GamePalette.leaf)
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.65), in: Circle())

            Text(statusMessage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(GamePalette.ink)
                .contentTransition(.numericText())

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 20,
                    bottomLeading: 24,
                    bottomTrailing: 18,
                    topTrailing: 26
                ),
                style: .continuous
            )
            .fill(GamePalette.cream)
            .shadow(color: GamePalette.deepLeaf.opacity(0.16), radius: 0, y: 4)
        }
        .overlay {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 20,
                    bottomLeading: 24,
                    bottomTrailing: 18,
                    topTrailing: 26
                ),
                style: .continuous
            )
            .stroke(.white.opacity(0.78), lineWidth: 2)
        }
        .animation(.easeInOut(duration: 0.25), value: phase)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var primaryAction: some View {
        if isButtPatTraining {
            if buttPatSessionCompleted {
                HStack(spacing: 10) {
                    Button(action: resetButtPatSession) {
                        Label("한 번 더", systemImage: "hand.raised.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                    }
                    .foregroundStyle(GamePalette.deepLeaf)
                    .background(GamePalette.yellow, in: Capsule())

                    Button(action: finishButtPatTraining) {
                        Label("마치기", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                    }
                    .foregroundStyle(.white)
                    .background(GamePalette.leaf, in: Capsule())
                }
                .font(.subheadline.weight(.heavy))
                .buttonStyle(.plain)
                .padding(5)
                .background(GamePalette.cream.opacity(0.9), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.78), lineWidth: 2) }
            }
        } else if phase == .idle {
            Button(action: callPet) {
                HStack(spacing: 9) {
                    Image(systemName: "waveform")
                        .font(.system(size: 17, weight: .heavy))

                    Text("오소야, 이리 와!")
                        .font(.headline.weight(.heavy))

                    Spacer(minLength: 0)

                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
            }
            .buttonStyle(.plain)
            .foregroundStyle(GamePalette.deepLeaf)
            .background {
                Capsule()
                    .fill(GamePalette.yellow)
                    .shadow(color: GamePalette.deepLeaf.opacity(0.26), radius: 0, y: 5)
            }
            .overlay { Capsule().stroke(GamePalette.creamHighlight, lineWidth: 3) }
            .accessibilityHint("혼자 놀고 있는 오소가 화면 가까이 다가옵니다")
        } else if phase == .attention {
            Button(action: respondToLookAtMe) {
                HStack(spacing: 9) {
                    Image(systemName: "eyes")
                    Text("응, 보고 있어!")
                    Spacer(minLength: 0)
                    Image(systemName: "heart.circle.fill")
                        .font(.title3)
                }
                    .font(.headline.weight(.heavy))
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .background {
                Capsule()
                    .fill(GamePalette.coral)
                    .shadow(color: GamePalette.deepLeaf.opacity(0.24), radius: 0, y: 5)
            }
            .overlay { Capsule().stroke(GamePalette.creamHighlight, lineWidth: 3) }
        } else {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(GamePalette.leaf)
                Text(phase == .close ? "오소를 쓰다듬어 주세요" : "오소를 지켜보는 중")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(GamePalette.deepLeaf)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background {
                Capsule()
                    .fill(GamePalette.cream.opacity(0.88))
                    .shadow(color: GamePalette.deepLeaf.opacity(0.14), radius: 0, y: 4)
            }
            .overlay { Capsule().stroke(.white.opacity(0.72), lineWidth: 2) }
        }
    }

    private var lookAtMeMenuOverlay: some View {
        ZStack {
            Color.black.opacity(0.16)
                .ignoresSafeArea()
                .onTapGesture { showsLookAtMeMenu = false }

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(GamePalette.aqua)
                        .frame(width: 70, height: 70)

                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 29, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .black))
                        .foregroundStyle(GamePalette.yellow)
                        .offset(x: 5, y: -5)
                }

                VStack(spacing: 6) {
                    Text("잠깐 봐줘!")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(GamePalette.ink)

                    Text("오소가 먼저 나를 찾는 순간을\n어떻게 만나볼까요?")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GamePalette.deepLeaf.opacity(0.78))
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 11) {
                    gameMenuButton(
                        title: "앱 안에서 바로 보기",
                        symbol: "eyes",
                        color: GamePalette.yellow,
                        foreground: GamePalette.deepLeaf
                    ) {
                        showsLookAtMeMenu = false
                        beginLookAtMe(LookAtMeScenario.allCases.randomElement() ?? .wantsCompany)
                    }

                    gameMenuButton(
                        title: "5초 뒤 알림으로 받기",
                        symbol: "bell.and.waves.left.and.right.fill",
                        color: GamePalette.leaf,
                        foreground: .white
                    ) {
                        showsLookAtMeMenu = false
                        scheduleLookAtMeNotification()
                    }
                }

                Button("다음에 할게") {
                    showsLookAtMeMenu = false
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(GamePalette.deepLeaf.opacity(0.68))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 26)
            .frame(maxWidth: 340)
            .background {
                UnevenRoundedRectangle(
                    cornerRadii: .init(
                        topLeading: 62,
                        bottomLeading: 48,
                        bottomTrailing: 64,
                        topTrailing: 46
                    ),
                    style: .continuous
                )
                .fill(GamePalette.cream)
                .shadow(color: GamePalette.deepLeaf.opacity(0.24), radius: 0, y: 8)
                .shadow(color: .black.opacity(0.12), radius: 26, y: 14)
            }
            .overlay {
                UnevenRoundedRectangle(
                    cornerRadii: .init(
                        topLeading: 62,
                        bottomLeading: 48,
                        bottomTrailing: 64,
                        topTrailing: 46
                    ),
                    style: .continuous
                )
                .stroke(GamePalette.creamHighlight, lineWidth: 4)
            }
            .padding(.horizontal, 22)
        }
    }

    private func gameMenuButton(
        title: String,
        symbol: String,
        color: Color,
        foreground: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 24)
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "plus.circle.fill")
            }
            .font(.subheadline.weight(.heavy))
            .padding(.horizontal, 17)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .foregroundStyle(foreground)
        .background {
            Capsule()
                .fill(color)
                .shadow(color: GamePalette.deepLeaf.opacity(0.18), radius: 0, y: 4)
        }
        .overlay { Capsule().stroke(.white.opacity(0.72), lineWidth: 2) }
    }

    private var statusSymbol: String {
        if isButtPatTraining {
            return buttPatSessionCompleted ? "heart.fill" : "hand.draw.fill"
        }

        return switch phase {
        case .idle:
            "leaf.fill"
        case .noticing:
            "ear.fill"
        case .approaching:
            "hare.fill"
        case .close:
            "hand.draw.fill"
        case .delighted:
            "heart.fill"
        case .returning:
            "pawprint.fill"
        case .attention:
            activeScenario?.symbol ?? "bell.fill"
        case .showing:
            "sparkles"
        }
    }

    private var statusMessage: String {
        if isButtPatTraining {
            switch phase {
            case .noticing:
                return "오소가 궁디팡팡 신호를 알아챘어요"
            case .approaching:
                return "손길을 받으러 가까이 오는 중이에요"
            case .close:
                return "오소가 편안히 손길을 기다리고 있어요"
            case .delighted:
                return buttPatResult?.reaction.title ?? "오소가 손길에 마음을 열었어요"
            default:
                break
            }
        }

        if let activeScenario {
            switch phase {
            case .attention:
                return activeScenario.sceneMessage
            case .showing:
                return activeScenario.responseMessage
            default:
                break
            }
        }

        if phase == .noticing, affinityStage.rawValue >= AffinityStage.familiar.rawValue {
            return "익숙한 목소리를 듣고 바로 돌아봤어요"
        }

        if phase == .close, affinityStage.rawValue >= AffinityStage.comfortable.rawValue {
            return "익숙한 듯 가까이 기대고 있어요"
        }

        return phase == .idle ? idleActivity : phase.message
    }

    private var affinityStage: AffinityStage {
        AffinityStage(
            points: intimacyManager.intimacyXP,
            relationshipLevel: intimacyManager.currentIntimacyLevel
        )
    }

    private var displayedPastureAngleIndex: Int {
        guard activeEventAnimationName == nil else { return 0 }
        let previewSteps = Int((rotationDragTranslation / rotationPointsPerAngle).rounded())
        return wrappedPastureAngle(pastureAngleIndex - previewSteps)
    }

    private var displayedSheepAngleIndex: Int {
        isButtPatTraining ? 4 : displayedPastureAngleIndex
    }

    private var effectiveSceneZoom: CGFloat {
        clampedSceneZoom(sceneZoom * pinchMagnification)
    }

    private var isShowingPastureOverview: Bool {
        sceneZoom <= minimumSceneZoom + 0.02
    }

    private var overviewVerticalOffset: CGFloat {
        let overviewProgress = min(1, max(0, (1 - effectiveSceneZoom) / (1 - minimumSceneZoom)))
        return -64 * overviewProgress
    }

    private var pastureRotationGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($rotationDragTranslation) { value, state, _ in
                guard phase == .idle, activeEventAnimationName == nil else { return }
                state = value.translation.width
            }
            .onEnded { value in
                guard phase == .idle, activeEventAnimationName == nil else { return }
                let angleSteps = Int((value.translation.width / rotationPointsPerAngle).rounded())
                guard angleSteps != 0 else { return }

                pastureAngleIndex = wrappedPastureAngle(pastureAngleIndex - angleSteps)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }

    private var pastureZoomGesture: some Gesture {
        MagnificationGesture(minimumScaleDelta: 0.01)
            .updating($pinchMagnification) { value, state, _ in
                state = value
            }
            .onEnded { value in
                withAnimation(.easeOut(duration: 0.18)) {
                    sceneZoom = clampedSceneZoom(sceneZoom * value)
                }
            }
    }

    private func wrappedPastureAngle(_ index: Int) -> Int {
        (index % pastureAngleCount + pastureAngleCount) % pastureAngleCount
    }

    private func clampedSceneZoom(_ value: CGFloat) -> CGFloat {
        min(maximumSceneZoom, max(minimumSceneZoom, value))
    }

    private func toggleSceneZoom() {
        withAnimation(.spring(duration: 0.32, bounce: 0.16)) {
            sceneZoom = isShowingPastureOverview ? 1 : minimumSceneZoom
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func pettingGesture(in sceneSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard phase == .close else { return }

                if isButtPatTraining {
                    guard !buttPatSessionCompleted else { return }

                    if buttPatStrokeStartedAt == nil {
                        guard isPointOnPet(value.startLocation, in: sceneSize) else { return }
                        buttPatStrokeStartedAt = .now
                        buttPatPreviousStrokeLocation = value.location
                        buttPatStrokeTravel = 0
                        buttPatStrokeIsOnPet = true
                    } else if let previousLocation = buttPatPreviousStrokeLocation {
                        let deltaX = value.location.x - previousLocation.x
                        let deltaY = value.location.y - previousLocation.y
                        buttPatStrokeTravel += hypot(deltaX, deltaY)
                        buttPatPreviousStrokeLocation = value.location
                    }

                    petRotation = max(-5, min(5, Double(value.translation.width / 24)))
                    petBounce = -min(6, abs(value.translation.width / 20))
                    return
                }

                let deltaX = value.translation.width - previousDragTranslation.width
                let deltaY = value.translation.height - previousDragTranslation.height
                dragDistance += hypot(deltaX, deltaY)
                previousDragTranslation = value.translation

                petRotation = max(-7, min(7, Double(value.translation.width / 18)))
                petBounce = -min(9, abs(value.translation.width / 14))

                if dragDistance > 90 {
                    reactToPetting()
                }
            }
            .onEnded { _ in
                if isButtPatTraining {
                    finishButtPatStroke()
                    return
                }

                previousDragTranslation = .zero
                if phase == .close {
                    withAnimation(.spring(duration: 0.35, bounce: 0.35)) {
                        petRotation = 0
                        petBounce = 0
                    }
                }
            }
    }

    private func isPointOnPet(_ point: CGPoint, in sceneSize: CGSize) -> Bool {
        let center = CGPoint(
            x: sceneSize.width * (0.5 + petPosition.width),
            y: sceneSize.height * (0.5 + petPosition.height) + petBounce
        )
        let radiusX = sceneSize.width * min(0.36, 0.1 * petScale)
        let radiusY = sceneSize.height * min(0.32, 0.085 * petScale)
        let normalizedX = (point.x - center.x) / max(radiusX, 1)
        let normalizedY = (point.y - center.y) / max(radiusY, 1)
        return normalizedX * normalizedX + normalizedY * normalizedY <= 1
    }

    private func finishButtPatStroke() {
        defer {
            buttPatStrokeStartedAt = nil
            buttPatPreviousStrokeLocation = nil
            buttPatStrokeTravel = 0
            buttPatStrokeIsOnPet = false

            if phase == .close {
                withAnimation(.spring(duration: 0.3, bounce: 0.28)) {
                    petRotation = 0
                    petBounce = 0
                }
            }
        }

        guard buttPatStrokeIsOnPet, !buttPatSessionCompleted else { return }
        let duration = buttPatStrokeStartedAt.map { Date.now.timeIntervalSince($0) } ?? 0
        let averageSpeed = duration > 0 ? Double(buttPatStrokeTravel) / duration : .infinity

        if buttPatStrokeTravel >= 44, duration >= 0.42, averageSpeed <= 430 {
            registerButtPatStroke()
        } else if buttPatStrokeTravel < 30 {
            buttPatGuidance = "톡 누르기보다 오소의 궁디를 따라 길게 쓸어주세요"
        } else {
            buttPatGuidance = "조금 놀랐어요. 더 천천히 손길을 건네볼까요?"
        }
    }

    private func registerButtPatStroke() {
        guard !buttPatSessionCompleted else { return }
        let nextCount = min(3, buttPatStrokeCount + 1)

        withAnimation(.spring(duration: 0.3, bounce: 0.48)) {
            buttPatStrokeCount = nextCount
            petScale = nextCount == 3 ? 3.08 : 3.01
            petBounce = -5
        }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()

        switch nextCount {
        case 1:
            buttPatGuidance = "손길을 알아챘어요. 같은 속도로 한 번 더"
        case 2:
            buttPatGuidance = "오소가 몸을 기대기 시작했어요"
        default:
            completeButtPatSession()
        }

        guard nextCount < 3 else { return }
        Task { @MainActor in
            await pause(milliseconds: 260)
            guard isButtPatTraining, !buttPatSessionCompleted else { return }
            withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
                petScale = 2.95
                petBounce = 0
            }
        }
    }

    private func completeButtPatSession() {
        let result = trainingManager.performButtPat()
        buttPatResult = result
        buttPatSessionCompleted = true
        timesPetted += 1
        affinityPulse += 1

        buttPatGuidance = switch result.reaction {
        case .surprised: "오소가 조심스럽게 손길을 받아들였어요"
        case .happy: "오소가 눈을 감고 손길에 몸을 기댔어요"
        case .excited: "오소가 손길을 알아보고 신나게 몸을 들썩여요"
        }

        phase = .delighted
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        withAnimation(.spring(duration: 0.42, bounce: 0.58)) {
            petScale = result.reaction == .excited ? 3.2 : 3.1
            petRotation = result.reaction == .surprised ? -6 : 5
            petBounce = result.reaction == .excited ? -14 : -8
        }

        Task { @MainActor in
            await pause(milliseconds: 520)
            guard isButtPatTraining, buttPatSessionCompleted else { return }
            withAnimation(.spring(duration: 0.38, bounce: 0.3)) {
                petScale = 2.95
                petRotation = 0
                petBounce = 0
            }
        }
    }

    private func beginButtPatTraining() {
        guard !isButtPatTraining else { return }
        flowTask?.cancel()
        roamingTask?.cancel()
        activeEventAnimationName = nil
        activeScenario = nil
        sceneZoom = 1
        isButtPatTraining = true
        resetButtPatProgress()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        flowTask = Task { @MainActor in
            phase = .noticing
            withAnimation(.spring(duration: 0.35, bounce: 0.4)) {
                petScale = 0.72
                petRotation = -7
                petBounce = -5
            }

            await pause(milliseconds: reduceMotion ? 150 : 340)
            guard !Task.isCancelled, isButtPatTraining else { return }

            phase = .approaching
            withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.82)) {
                petPosition = CGSize(width: 0, height: 0.13)
                petScale = 2.85
                petRotation = 0
                petBounce = 0
            }

            await pause(milliseconds: reduceMotion ? 240 : 880)
            guard !Task.isCancelled, isButtPatTraining else { return }

            phase = .close
            buttPatGuidance = "오소의 궁디를 천천히 길게 쓸어주세요"
            withAnimation(.spring(duration: 0.4, bounce: 0.24)) {
                petScale = 2.95
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func resetButtPatSession() {
        guard isButtPatTraining else { return }
        resetButtPatProgress()
        phase = .close
        withAnimation(.spring(duration: 0.34, bounce: 0.25)) {
            petScale = 2.95
            petRotation = 0
            petBounce = 0
        }
    }

    private func resetButtPatProgress() {
        buttPatStrokeCount = 0
        buttPatStrokeStartedAt = nil
        buttPatPreviousStrokeLocation = nil
        buttPatStrokeTravel = 0
        buttPatStrokeIsOnPet = false
        buttPatGuidance = "오소가 가까이 오면 궁디를 천천히 쓸어주세요"
        buttPatSessionCompleted = false
        buttPatResult = nil
    }

    private func finishButtPatTraining() {
        guard isButtPatTraining else { return }
        flowTask?.cancel()
        isButtPatTraining = false
        resetButtPatProgress()
        flowTask = Task { @MainActor in
            await returnToPasture()
        }
    }

    private func startBreathing() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
            breathing = true
        }
    }

    private func startRoaming() {
        roamingTask?.cancel()

        roamingTask = Task { @MainActor in
            await pause(milliseconds: 900)

            while !Task.isCancelled {
                guard phase == .idle else { return }

                var nextIndex = Int.random(in: pastureWaypoints.indices)
                while nextIndex == waypointIndex {
                    nextIndex = Int.random(in: pastureWaypoints.indices)
                }

                let waypoint = pastureWaypoints[nextIndex]
                let isMovingRight = waypoint.position.width > petPosition.width
                let travelDuration = reduceMotion ? 0.2 : Double.random(in: 2.4...3.5)

                waypointIndex = nextIndex
                idleActivity = waypoint.activity

                withAnimation(.easeInOut(duration: travelDuration)) {
                    petPosition = waypoint.position
                    petScale = waypoint.scale
                }

                if reduceMotion {
                    await pause(milliseconds: 250)
                } else {
                    let stepCount = max(6, Int(travelDuration / 0.26))

                    for step in 0..<stepCount {
                        guard !Task.isCancelled, phase == .idle else { return }

                        withAnimation(.easeInOut(duration: 0.14)) {
                            petBounce = step.isMultiple(of: 2) ? -5 : 1
                            petRotation = step.isMultiple(of: 2)
                                ? (isMovingRight ? 2.5 : -2.5)
                                : (isMovingRight ? -1.5 : 1.5)
                        }

                        await pause(milliseconds: 260)
                    }
                }

                guard !Task.isCancelled, phase == .idle else { return }

                withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                    petBounce = 0
                    petRotation = 0
                }

                idleActivity = "잠깐 멈춰 주변을 둘러보고 있어요"
                await pause(milliseconds: Int.random(in: 900...1_800))
            }
        }
    }

    private func scheduleLookAtMeNotification() {
        Task { @MainActor in
            let scheduled = await notificationCoordinator.scheduleTestNotification()

            if scheduled {
                notificationAlertTitle = "오소가 곧 먼저 부를 거예요"
                notificationAlertMessage = "5초 뒤 ‘잠깐 봐줘’ 알림이 도착합니다. 앱을 잠시 닫아두고 알림을 눌러보세요."
            } else {
                notificationAlertTitle = "알림을 보낼 수 없어요"
                notificationAlertMessage = "설정에서 OSO의 알림 권한을 허용한 뒤 다시 시도해 주세요."
            }

            showsNotificationAlert = true
        }
    }

    private func beginLookAtMe(_ scenario: LookAtMeScenario) {
        flowTask?.cancel()
        roamingTask?.cancel()

        let targetIndex = min(scenario.waypointIndex, pastureWaypoints.count - 1)
        let target = pastureWaypoints[targetIndex]
        activeScenario = scenario
        activeEventAnimationName = reduceMotion ? nil : scenario.discoveryAnimationName
        waypointIndex = targetIndex
        phase = .attention

        withAnimation(.spring(duration: reduceMotion ? 0.2 : 0.8, bounce: 0.32)) {
            petPosition = target.position
            petScale = target.scale * 1.12
            petRotation = 0
            petBounce = -4
        }

        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func respondToLookAtMe() {
        guard phase == .attention, let activeScenario else { return }
        flowTask?.cancel()
        requestsAnswered += 1
        increaseAffinity(by: 3)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        flowTask = Task { @MainActor in
            phase = .showing

            if reduceMotion {
                activeEventAnimationName = nil
                withAnimation(.easeInOut(duration: 0.2)) {
                    petScale *= 1.08
                    petRotation = 0
                    petBounce = 0
                }
                await pause(milliseconds: 1_200)
            } else {
                activeEventAnimationName = activeScenario.responseAnimationName
                await pause(milliseconds: activeScenario.responseAnimationDurationMilliseconds)
            }
            guard !Task.isCancelled else { return }

            activeEventAnimationName = nil
            self.activeScenario = nil
            phase = .idle
            petRotation = 0
            startRoaming()
        }
    }

    private func increaseAffinity(by amount: Int) {
        withAnimation(.spring(duration: 0.42, bounce: 0.45)) {
            intimacyManager.addIntimacy(amount)
            affinityPulse += 1
        }
    }

    private func callPet() {
        guard phase == .idle else { return }
        flowTask?.cancel()
        roamingTask?.cancel()
        timesCalled += 1
        let relationship = affinityStage
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()

        flowTask = Task { @MainActor in
            phase = .noticing
            withAnimation(.spring(duration: 0.45, bounce: 0.45)) {
                petScale = 0.70
                petRotation = -8
                petBounce = -7
            }

            await pause(milliseconds: relationship.noticeDelay)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(duration: 0.34, bounce: 0.42)) {
                petRotation = 7
                petBounce = 0
            }

            await pause(milliseconds: max(180, relationship.noticeDelay - 100))
            guard !Task.isCancelled else { return }

            phase = .approaching
            let approachDuration = reduceMotion ? 0.2 : relationship.approachDuration
            withAnimation(.easeInOut(duration: approachDuration)) {
                petPosition = CGSize(width: 0, height: 0.13)
                petScale = 2.85
                petRotation = 0
            }

            if !reduceMotion {
                let approachSteps = max(5, Int(approachDuration / 0.145))
                for step in 0..<approachSteps {
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.12)) {
                        petBounce = step.isMultiple(of: 2) ? -9 : 2
                        petRotation = step.isMultiple(of: 2) ? -2.5 : 2.5
                    }
                    await pause(milliseconds: 145)
                }
            } else {
                await pause(milliseconds: 250)
            }

            guard !Task.isCancelled else { return }
            phase = .close
            withAnimation(.spring(duration: 0.42, bounce: 0.25)) {
                petScale = 2.95
                petRotation = 0
                petBounce = 0
            }
            increaseAffinity(by: 1)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func reactToPetting() {
        guard phase == .close else { return }
        flowTask?.cancel()
        dragDistance = 0
        previousDragTranslation = .zero
        timesPetted += 1
        increaseAffinity(by: 2)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        flowTask = Task { @MainActor in
            phase = .delighted
            withAnimation(.spring(duration: 0.38, bounce: 0.55)) {
                petScale = 3.16
                petRotation = -5
                petBounce = -10
            }

            await pause(milliseconds: 420)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(duration: 0.42, bounce: 0.5)) {
                petRotation = 5
                petBounce = 0
            }

            await pause(milliseconds: 900)
            guard !Task.isCancelled else { return }
            await returnToPasture()
        }
    }

    @MainActor
    private func returnToPasture() async {
        phase = .returning
        withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 1.25)) {
            petScale = 0.62
            petPosition = idlePosition
            petRotation = -2
            petBounce = 0
        }

        await pause(milliseconds: reduceMotion ? 250 : 1350)
        guard !Task.isCancelled else { return }
        activeEventAnimationName = nil
        activeScenario = nil
        phase = .idle
        startRoaming()
    }

    private func resetFlow() {
        flowTask?.cancel()
        roamingTask?.cancel()
        isButtPatTraining = false
        resetButtPatProgress()
        dragDistance = 0
        previousDragTranslation = .zero
        waypointIndex = 0
        idleActivity = pastureWaypoints[0].activity
        activeEventAnimationName = nil
        activeScenario = nil
        pastureAngleIndex = 0

        withAnimation(.spring(duration: 0.42, bounce: 0.22)) {
            phase = .idle
            sceneZoom = 1
            petScale = 0.62
            petPosition = idlePosition
            petRotation = -2
            petBounce = 0
        }

        startRoaming()
    }

    private func pause(milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}

#Preview {
    HomeCamView()
}

private struct PetEventVideoView: UIViewRepresentable {
    let resourceName: String

    func makeUIView(context: Context) -> PetEventPlayerView {
        let view = PetEventPlayerView()
        view.play(resourceName: resourceName)
        return view
    }

    func updateUIView(_ uiView: PetEventPlayerView, context: Context) {
        uiView.play(resourceName: resourceName)
    }

    static func dismantleUIView(_ uiView: PetEventPlayerView, coordinator: Void) {
        uiView.stop()
    }
}

private final class PetEventPlayerView: UIView {
    override static var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    private var player: AVPlayer?
    private var currentResourceName: String?

    private var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playerLayer.backgroundColor = UIColor.clear.cgColor
        playerLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func play(resourceName: String) {
        guard currentResourceName != resourceName else { return }

        let resourceURL = Bundle.main.url(forResource: resourceName, withExtension: "mp4")
            ?? Bundle.main.url(
                forResource: resourceName,
                withExtension: "mp4",
                subdirectory: "EventAnimations"
            )

        guard let resourceURL else {
            assertionFailure("Missing pet event animation: \(resourceName).mp4")
            return
        }

        player?.pause()
        let player = AVPlayer(url: resourceURL)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        playerLayer.player = player
        currentResourceName = resourceName
        self.player = player
        player.play()
    }

    func stop() {
        player?.pause()
        playerLayer.player = nil
        player = nil
        currentResourceName = nil
    }
}

private struct AffinitySheet: View {
    @Environment(\.dismiss) private var dismiss

    let stage: AffinityStage
    let progress: Double
    let timesCalled: Int
    let timesPetted: Int
    let requestsAnswered: Int

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [GamePalette.skyTop.opacity(0.72), GamePalette.skyBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("우리 사이")
                                .font(.title2.weight(.heavy))
                                .foregroundStyle(GamePalette.ink)

                            Text("함께한 시간이 만든 변화예요")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(GamePalette.deepLeaf.opacity(0.72))
                        }

                        Spacer()

                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .heavy))
                                .frame(width: 42, height: 42)
                                .background {
                                    Circle()
                                        .fill(GamePalette.cream)
                                        .shadow(color: GamePalette.deepLeaf.opacity(0.16), radius: 0, y: 3)
                                }
                                .overlay { Circle().stroke(.white.opacity(0.8), lineWidth: 2) }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(GamePalette.deepLeaf)
                    }

                    VStack(spacing: 15) {
                        stagePath

                        Image(systemName: stage.symbol)
                            .font(.system(size: 38, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 76, height: 76)
                            .background {
                                Circle()
                                    .fill(GamePalette.coral)
                                    .shadow(color: GamePalette.deepLeaf.opacity(0.2), radius: 0, y: 5)
                            }
                            .overlay { Circle().stroke(GamePalette.creamHighlight, lineWidth: 5) }

                        VStack(spacing: 7) {
                            Text(stage.title)
                                .font(.title3.weight(.heavy))
                                .foregroundStyle(GamePalette.ink)

                            Text(stage.description)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(GamePalette.deepLeaf.opacity(0.76))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 22)
                    .gamePanel()

                    VStack(alignment: .leading, spacing: 12) {
                        Label("다음에 보여줄 모습", systemImage: "sparkles")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(GamePalette.ink)

                        ProgressView(value: progress)
                            .tint(GamePalette.aqua)
                            .scaleEffect(x: 1, y: 1.55, anchor: .center)

                        Text(stage.nextBehavior)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GamePalette.deepLeaf.opacity(0.76))
                    }
                    .padding(18)
                    .gamePanel()

                    VStack(alignment: .leading, spacing: 14) {
                        Label("함께한 흔적", systemImage: "clock.fill")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(GamePalette.ink)

                        AffinityMemoryRow(
                            symbol: "waveform",
                            label: "이름을 불러준 순간",
                            count: timesCalled,
                            color: GamePalette.aqua
                        )
                        AffinityMemoryRow(
                            symbol: "hand.draw.fill",
                            label: "쓰다듬어 준 순간",
                            count: timesPetted,
                            color: GamePalette.coral
                        )
                        AffinityMemoryRow(
                            symbol: "bell.badge.fill",
                            label: "먼저 찾았을 때 와준 순간",
                            count: requestsAnswered,
                            color: GamePalette.yellow
                        )
                    }
                    .padding(18)
                    .gamePanel()

                    Button("좋아!") {
                        dismiss()
                    }
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(GamePalette.deepLeaf)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background {
                        Capsule()
                            .fill(GamePalette.yellow)
                            .shadow(color: GamePalette.deepLeaf.opacity(0.22), radius: 0, y: 5)
                    }
                    .overlay { Capsule().stroke(GamePalette.creamHighlight, lineWidth: 3) }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 30)
            }
        }
        .fontDesign(.rounded)
        .presentationDetents([.medium, .large])
    }

    private var stagePath: some View {
        HStack(spacing: 10) {
            ForEach(AffinityStage.allCases, id: \.rawValue) { item in
                Image(systemName: item.symbol)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(item.rawValue <= stage.rawValue ? .white : GamePalette.deepLeaf.opacity(0.28))
                    .frame(width: 44, height: 44)
                    .background(
                        item.rawValue <= stage.rawValue ? GamePalette.leaf : Color.white.opacity(0.58),
                        in: Circle()
                    )
                    .overlay {
                        Circle()
                            .stroke(
                                item == stage ? GamePalette.yellow : Color.white.opacity(0.75),
                                lineWidth: item == stage ? 4 : 2
                            )
                    }
                    .scaleEffect(item == stage ? 1.12 : 1)
                    .accessibilityLabel(item.title)
            }
        }
    }
}

private struct AffinityMemoryRow: View {
    let symbol: String
    let label: String
    let count: Int
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(GamePalette.ink)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.84), in: Circle())

            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GamePalette.ink)

            Spacer()

            Text("\(count)번")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(GamePalette.deepLeaf)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.58), in: Capsule())
        }
    }
}

private extension View {
    func gamePanel() -> some View {
        background {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 34,
                    bottomLeading: 28,
                    bottomTrailing: 38,
                    topTrailing: 26
                ),
                style: .continuous
            )
            .fill(GamePalette.cream)
            .shadow(color: GamePalette.deepLeaf.opacity(0.16), radius: 0, y: 5)
        }
        .overlay {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 34,
                    bottomLeading: 28,
                    bottomTrailing: 38,
                    topTrailing: 26
                ),
                style: .continuous
            )
            .stroke(.white.opacity(0.78), lineWidth: 3)
        }
    }
}
