import SwiftUI

struct ButtPatTrainingView: View {
    @EnvironmentObject private var intimacyManager: IntimacyManager
    @EnvironmentObject private var trainingManager: TrainingManager
    @State private var lastResult: ButtPatResult?
    @State private var isReacting = false
    @State private var isTouching = false
    @State private var gentleStrokeCount = 0
    @State private var strokeStartedAt: Date?
    @State private var previousStrokeLocation: CGPoint?
    @State private var strokeTravel: CGFloat = 0
    @State private var guidanceMessage = "오소의 털을 손가락으로 천천히 쓸어주세요"
    @State private var sessionCompleted = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TrainingPalette.sky, TrainingPalette.grass],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    petPanel
                    reactionPanel
                    levelPanel
                }
                .padding(20)
            }
        }
        .fontDesign(.rounded)
        .navigationTitle("궁디팡팡")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var petPanel: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(isTouching ? TrainingPalette.yellow.opacity(0.52) : .white.opacity(0.7))
                    .frame(width: 194, height: 194)
                    .overlay {
                        Circle()
                            .stroke(
                                sessionCompleted ? TrainingPalette.coral : TrainingPalette.aqua.opacity(0.55),
                                lineWidth: 4
                            )
                    }

                Image("ButtPatSheep")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 164, height: 164)
                    .rotationEffect(.degrees(isReacting ? 5 : 0))
                    .scaleEffect(isTouching ? 1.04 : (isReacting ? 1.08 : 1))
                    .shadow(color: TrainingPalette.ink.opacity(0.16), radius: 8, y: 5)

                if !sessionCompleted {
                    Image(systemName: isTouching ? "hand.draw.fill" : "hand.point.up.left.fill")
                        .font(.system(size: 24, weight: .black))
                        .foregroundStyle(isTouching ? TrainingPalette.coral : TrainingPalette.leaf)
                        .padding(10)
                        .background(TrainingPalette.cream.opacity(0.94), in: Circle())
                        .offset(x: 73, y: 67)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Circle())
            .gesture(pettingGesture)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("쓰다듬을 기다리는 오소")
            .accessibilityHint("천천히 쓰다듬으면 오소의 마음이 편안해집니다")
            .accessibilityAction(named: "천천히 쓰다듬기") {
                registerGentleStroke()
            }

            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < gentleStrokeCount ? "heart.fill" : "heart")
                        .font(.title3.weight(.black))
                        .foregroundStyle(index < gentleStrokeCount ? TrainingPalette.coral : TrainingPalette.ink.opacity(0.25))
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityLabel("편안함 \(gentleStrokeCount) / 3")

            Text(guidanceMessage)
                .font(.subheadline.weight(.bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(TrainingPalette.ink.opacity(0.72))

            if sessionCompleted {
                Button(action: resetSession) {
                    Label("다시 손 내밀기", systemImage: "hand.raised.fill")
                        .font(.subheadline.weight(.black))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(TrainingPalette.leaf, in: Capsule())
            }

            Text("함께 교감한 횟수 \(intimacyManager.buttPatCount)회")
                .font(.caption.weight(.bold))
                .foregroundStyle(TrainingPalette.ink.opacity(0.58))
        }
        .padding(22)
        .trainingPanel()
    }

    private var reactionPanel: some View {
        VStack(spacing: 6) {
            Text(lastResult?.reaction.title ?? "오소의 반응을 살펴보세요")
                .font(.title2.weight(.black))
                .foregroundStyle(TrainingPalette.ink)

            Text(reactionDetail)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(TrainingPalette.ink.opacity(0.68))

            if let result = lastResult, result.intimacyReward > 0 {
                Label("마음이 조금 더 가까워졌어요", systemImage: "heart.fill")
                    .font(.headline.weight(.black))
                    .foregroundStyle(TrainingPalette.coral)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .trainingPanel()
    }

    private var reactionDetail: String {
        guard let result = lastResult else {
            return "빠르게 두드리기보다 천천히 쓰다듬을 때\n오소가 더 편안해져요"
        }
        if result.intimacyReward == 0, result.rewardCooldownRemaining > 0 {
            return "\(result.reaction.detail)\n지금은 곁에 머무는 것만으로도 충분해요"
        }
        return result.reaction.detail
    }

    private var levelPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("반응 단계", systemImage: "heart.text.square.fill")
                .font(.headline.weight(.black))
                .foregroundStyle(TrainingPalette.ink)

            reactionRow(level: .level1, title: "움찔", detail: "조금 놀라지만 곁에 있어요")
            reactionRow(level: .level2, title: "좋아해요", detail: "꼬리를 살랑이며 반겨요")
            reactionRow(level: .level3, title: "???", detail: "더 친해지면 알 수 있어요")
        }
        .padding(19)
        .trainingPanel()
    }

    private func reactionRow(
        level: IntimacyLevel,
        title: String,
        detail: String
    ) -> some View {
        let isUnlocked = intimacyManager.currentIntimacyLevel.rawValue >= level.rawValue
        let visibleTitle = level == .level3 && isUnlocked ? "신나게 폴짝" : title

        return HStack(spacing: 11) {
            Image(systemName: isUnlocked ? "checkmark.circle.fill" : "lock.fill")
                .foregroundStyle(isUnlocked ? TrainingPalette.leaf : TrainingPalette.ink.opacity(0.4))
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.55), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("Lv.\(level.rawValue) · \(visibleTitle)")
                    .font(.subheadline.weight(.black))
                Text(isUnlocked ? detail : "친밀도 \(level.requiredXP)에서 해금")
                    .font(.caption.weight(.semibold))
                    .opacity(0.65)
            }

            Spacer()
        }
        .foregroundStyle(TrainingPalette.ink)
        .padding(12)
        .background(.white.opacity(isUnlocked ? 0.58 : 0.34), in: Capsule())
    }

    private var pettingGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !sessionCompleted else { return }
                if strokeStartedAt == nil {
                    strokeStartedAt = .now
                    previousStrokeLocation = value.location
                    strokeTravel = 0
                } else if let previousStrokeLocation {
                    let dx = value.location.x - previousStrokeLocation.x
                    let dy = value.location.y - previousStrokeLocation.y
                    strokeTravel += (dx * dx + dy * dy).squareRoot()
                    self.previousStrokeLocation = value.location
                }
                isTouching = true
            }
            .onEnded { _ in
                guard !sessionCompleted else { return }
                let duration = strokeStartedAt.map { Date.now.timeIntervalSince($0) } ?? 0
                let averageSpeed = duration > 0 ? Double(strokeTravel) / duration : .infinity

                isTouching = false
                strokeStartedAt = nil
                previousStrokeLocation = nil

                if strokeTravel >= 44, duration >= 0.42, averageSpeed <= 430 {
                    registerGentleStroke()
                } else if strokeTravel < 30 {
                    guidanceMessage = "톡 누르기보다 털을 따라 길게 쓸어주세요"
                } else {
                    guidanceMessage = "조금 놀랐어요. 더 천천히 손길을 건네볼까요?"
                }
                strokeTravel = 0
            }
    }

    private func registerGentleStroke() {
        guard !sessionCompleted else { return }
        let nextCount = min(3, gentleStrokeCount + 1)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.58)) {
            gentleStrokeCount = nextCount
            isReacting = true
        }

        switch nextCount {
        case 1:
            guidanceMessage = "손길을 알아챘어요. 같은 속도로 한 번 더"
        case 2:
            guidanceMessage = "오소가 몸을 기대기 시작했어요"
        default:
            completeBondingSession()
        }

        Task {
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.spring(response: 0.28, dampingFraction: 0.68)) {
                isReacting = false
            }
        }
    }

    private func completeBondingSession() {
        let result = trainingManager.performButtPat()
        lastResult = result
        withAnimation(.spring(response: 0.34, dampingFraction: 0.62)) {
            sessionCompleted = true
        }
        guidanceMessage = switch result.reaction {
        case .surprised: "오소가 조심스럽게 손길을 받아들였어요"
        case .happy: "오소가 눈을 감고 손길에 몸을 기댔어요"
        case .excited: "오소가 손길을 알아보고 신나게 몸을 들썩여요"
        }
    }

    private func resetSession() {
        withAnimation(.easeInOut(duration: 0.2)) {
            gentleStrokeCount = 0
            sessionCompleted = false
            lastResult = nil
            guidanceMessage = "오소의 털을 손가락으로 천천히 쓸어주세요"
        }
    }
}
