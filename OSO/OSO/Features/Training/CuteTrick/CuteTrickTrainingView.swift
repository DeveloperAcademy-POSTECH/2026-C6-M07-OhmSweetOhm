import SwiftUI

struct CuteTrickTrainingView: View {
    @EnvironmentObject private var intimacyManager: IntimacyManager
    @EnvironmentObject private var trainingManager: TrainingManager
    @State private var selectedTrick: CuteTrick = .wave
    @State private var lastResult: CuteTrickResult?
    @State private var performancePhase = false
    @State private var cuePoints: [CGPoint] = []
    @State private var cueStartedAt: Date?
    @State private var isReceivingCue = false
    @State private var isWaitingForResponse = false
    @State private var cueMessage = "손을 좌우로 천천히 움직여 인사해 주세요"
    @State private var cueTask: Task<Void, Never>?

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
                    trickPicker
                    practicePanel
                }
                .padding(20)
            }
        }
        .fontDesign(.rounded)
        .navigationTitle("예쁜짓")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            cueTask?.cancel()
        }
    }

    private var petPanel: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.7))
                    .frame(width: 174, height: 174)

                Image("ButtPatSheep")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 146, height: 146)
                    .rotationEffect(.degrees(rotationAngle))
                    .offset(x: horizontalOffset, y: performancePhase ? -8 : 0)
                    .scaleEffect(performancePhase && selectedTrick == .special ? 1.12 : 1)
                    .shadow(color: TrainingPalette.ink.opacity(0.16), radius: 8, y: 5)
            }
            .accessibilityLabel("예쁜짓을 연습하는 오소")

            Text(lastResult == nil ? "예쁜짓 연습해볼까?" : resultTitle)
                .font(.title2.weight(.black))
                .foregroundStyle(TrainingPalette.ink)

            Text("함께 맞춘 신호 \(intimacyManager.cuteTrickCount)회")
                .font(.caption.weight(.bold))
                .foregroundStyle(TrainingPalette.ink.opacity(0.62))
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .trainingPanel()
    }

    private var trickPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("배울 행동", systemImage: "sparkles")
                .font(.headline.weight(.black))
                .foregroundStyle(TrainingPalette.ink)

            ForEach(CuteTrick.allCases) { trick in
                trickRow(trick)
            }
        }
        .padding(18)
        .trainingPanel()
    }

    private func trickRow(_ trick: CuteTrick) -> some View {
        let isUnlocked = intimacyManager.isUnlocked(trick.unlock)
        let isSelected = selectedTrick == trick && isUnlocked
        let title = trick == .special && !isUnlocked ? "???" : trick.title

        return Button {
            guard isUnlocked else { return }
            selectTrick(trick)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isUnlocked ? trick.symbol : "lock.fill")
                    .font(.system(size: 17, weight: .black))
                    .foregroundStyle(isUnlocked ? TrainingPalette.leaf : TrainingPalette.ink.opacity(0.4))
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.6), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.weight(.black))
                    Text(isUnlocked
                        ? "Lv.\(trick.unlock.requiredLevel.rawValue) 행동"
                        : intimacyManager.unlockDescription(for: trick.unlock))
                        .font(.caption.weight(.semibold))
                        .opacity(0.65)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(TrainingPalette.coral)
                }
            }
            .foregroundStyle(TrainingPalette.ink)
            .padding(12)
            .background(
                isSelected ? TrainingPalette.yellow.opacity(0.72) : .white.opacity(isUnlocked ? 0.56 : 0.32),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .disabled(!isUnlocked)
        .accessibilityHint(isUnlocked ? "이 행동을 선택합니다" : intimacyManager.unlockDescription(for: trick.unlock))
    }

    private var practicePanel: some View {
        VStack(spacing: 14) {
            Label("오소에게 신호 보내기", systemImage: "hand.draw.fill")
                .font(.headline.weight(.black))
                .foregroundStyle(TrainingPalette.ink)

            if let result = lastResult {
                Text(resultMessage(result))
                    .font(.subheadline.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink.opacity(0.72))
            } else {
                Text(cueMessage)
                    .font(.subheadline.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink.opacity(0.72))
            }

            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.white.opacity(isReceivingCue ? 0.78 : 0.58))
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(
                                isReceivingCue ? TrainingPalette.coral : TrainingPalette.aqua.opacity(0.62),
                                style: StrokeStyle(lineWidth: 3, dash: [8, 7])
                            )
                    }

                if cuePoints.count > 1 {
                    Path { path in
                        guard let firstPoint = cuePoints.first else { return }
                        path.move(to: firstPoint)
                        for point in cuePoints.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(
                        TrainingPalette.coral,
                        style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round)
                    )
                    .padding(8)
                } else if isWaitingForResponse {
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(TrainingPalette.leaf)
                        Text("오소가 신호를 살펴보는 중…")
                            .font(.subheadline.weight(.black))
                            .foregroundStyle(TrainingPalette.ink)
                    }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: cueSymbol)
                            .font(.system(size: 42, weight: .black))
                            .foregroundStyle(TrainingPalette.leaf)
                        Text(cueInstruction)
                            .font(.caption.weight(.bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(TrainingPalette.ink.opacity(0.64))
                    }
                    .padding(.horizontal, 18)
                }
            }
            .frame(height: 170)
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .gesture(cueGesture)
            .allowsHitTesting(!isWaitingForResponse)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(selectedTrick.title) 신호 영역")
            .accessibilityHint(cueInstruction)
            .accessibilityAction(named: "신호 보내기") {
                receiveSuccessfulCue()
            }
        }
        .padding(18)
        .trainingPanel()
    }

    private var resultTitle: String {
        guard let result = lastResult else { return "예쁜짓 연습해볼까?" }
        return result.intimacyReward > 0 ? "마음이 통했어요!" : "신호를 기억하고 있어요"
    }

    private func resultMessage(_ result: CuteTrickResult) -> String {
        if result.intimacyReward > 0 {
            return "서로의 몸짓을 기다리고 알아본 시간이\n오소의 마음에 남았어요"
        }
        if result.rewardCooldownRemaining > 0 {
            return "오소는 방금 나눈 신호를 기억하고 있어요"
        }
        return "오소와 이미 가장 가까운 사이예요"
    }

    private var rotationAngle: Double {
        guard performancePhase else { return 0 }
        return switch selectedTrick {
        case .wave: -7
        case .spin: 360
        case .special: 5
        }
    }

    private var horizontalOffset: CGFloat {
        performancePhase && selectedTrick == .wave ? 9 : 0
    }

    private var cueSymbol: String {
        switch selectedTrick {
        case .wave: "arrow.left.and.right"
        case .spin: "arrow.trianglehead.2.clockwise.rotate.90"
        case .special: "hand.raised.fill"
        }
    }

    private var cueInstruction: String {
        switch selectedTrick {
        case .wave: "이 공간에서 손가락을 좌우로 길게 움직여 보세요"
        case .spin: "원을 한 바퀴 천천히 그려 보세요"
        case .special: "크게 움직이지 말고 1초 동안 손을 얹어 주세요"
        }
    }

    private var cueGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !isWaitingForResponse else { return }
                if cueStartedAt == nil {
                    cueStartedAt = .now
                    cuePoints = [value.location]
                    isReceivingCue = true
                    lastResult = nil
                } else {
                    cuePoints.append(value.location)
                }
            }
            .onEnded { _ in
                guard !isWaitingForResponse else { return }
                let duration = cueStartedAt.map { Date.now.timeIntervalSince($0) } ?? 0
                let isValid = isValidCue(duration: duration)
                cueStartedAt = nil
                isReceivingCue = false

                if isValid {
                    receiveSuccessfulCue()
                } else {
                    cueMessage = retryMessage
                    withAnimation(.easeOut(duration: 0.22)) {
                        cuePoints = []
                    }
                }
            }
    }

    private var retryMessage: String {
        switch selectedTrick {
        case .wave: "오소가 보기 쉽게 좌우로 조금 더 길게 움직여 보세요"
        case .spin: "시작점으로 돌아오도록 큰 원을 그려 보세요"
        case .special: "조금 더 차분하게 1초 동안 손을 머물러 주세요"
        }
    }

    private func isValidCue(duration: TimeInterval) -> Bool {
        guard let first = cuePoints.first, let last = cuePoints.last else { return false }
        let directX = abs(last.x - first.x)
        let directY = abs(last.y - first.y)
        let pathLength = zip(cuePoints, cuePoints.dropFirst()).reduce(CGFloat.zero) { partial, pair in
            let dx = pair.1.x - pair.0.x
            let dy = pair.1.y - pair.0.y
            return partial + (dx * dx + dy * dy).squareRoot()
        }

        switch selectedTrick {
        case .wave:
            return directX >= 88 && directY <= 85 && pathLength >= 88
        case .spin:
            let xs = cuePoints.map(\.x)
            let ys = cuePoints.map(\.y)
            guard let minX = xs.min(), let maxX = xs.max(),
                  let minY = ys.min(), let maxY = ys.max() else { return false }
            let closesLoop = ((last.x - first.x) * (last.x - first.x)
                + (last.y - first.y) * (last.y - first.y)).squareRoot() <= 95
            return pathLength >= 220 && maxX - minX >= 72 && maxY - minY >= 72 && closesLoop
        case .special:
            return duration >= 1 && pathLength <= 48
        }
    }

    private func receiveSuccessfulCue() {
        guard !isWaitingForResponse else { return }
        cueTask?.cancel()
        isWaitingForResponse = true
        cueMessage = "오소가 신호를 살펴보는 중…"
        withAnimation(.easeOut(duration: 0.2)) {
            cuePoints = []
        }

        cueTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled,
                  let result = trainingManager.performCuteTrick(selectedTrick) else { return }

            lastResult = result
            isWaitingForResponse = false
            withAnimation(.spring(response: selectedTrick == .spin ? 0.7 : 0.25, dampingFraction: 0.55)) {
                performancePhase = true
            }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.68)) {
                performancePhase = false
            }
        }
    }

    private func selectTrick(_ trick: CuteTrick) {
        cueTask?.cancel()
        selectedTrick = trick
        lastResult = nil
        cuePoints = []
        cueStartedAt = nil
        isReceivingCue = false
        isWaitingForResponse = false
        performancePhase = false
        cueMessage = switch trick {
        case .wave: "손을 좌우로 천천히 움직여 인사해 주세요"
        case .spin: "오소가 볼 수 있게 큰 원을 그려 주세요"
        case .special: "손을 얹고 잠시 기다려 주세요"
        }
    }
}
