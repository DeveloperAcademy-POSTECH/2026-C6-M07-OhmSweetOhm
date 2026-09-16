import SwiftUI

struct WalkView: View {
    @EnvironmentObject private var walkSessionManager: WalkSessionManager
    @State private var isInviting = false
    @State private var invitationProgress: CGFloat = 0
    @State private var petBreathing = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TrainingPalette.sky, TrainingPalette.grass],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                petBadge

                switch walkSessionManager.state {
                case .idle:
                    startContent
                case .walking:
                    walkingContent
                case .completed:
                    completedContent
                }

                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .fontDesign(.rounded)
        .navigationTitle("산책하기")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: true)) {
                petBreathing = true
            }
        }
    }

    private var petBadge: some View {
        ZStack {
            Circle()
                .fill(TrainingPalette.cream)
                .frame(width: 144, height: 144)
                .shadow(color: TrainingPalette.ink.opacity(0.16), radius: 0, y: 7)
                .overlay { Circle().stroke(.white.opacity(0.88), lineWidth: 4) }

            Image("ButtPatSheep")
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .scaleEffect(isInviting ? 1.06 : (petBreathing ? 1.025 : 1))
                .shadow(color: TrainingPalette.ink.opacity(0.14), radius: 7, y: 4)
        }
        .accessibilityLabel("오소")
    }

    private var startContent: some View {
        VStack(spacing: 18) {
            VStack(spacing: 7) {
                Text("같이 산책 갈까?")
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(TrainingPalette.ink)

                Text("오소에게 손을 내밀고, 서로의 걸음에 맞춰 걸어봐요")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink.opacity(0.68))
            }

            ZStack {
                Capsule()
                    .fill(TrainingPalette.yellow)
                    .shadow(color: TrainingPalette.ink.opacity(0.2), radius: 0, y: 5)

                Capsule()
                    .trim(from: 0, to: invitationProgress)
                    .stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .padding(3)

                Label(isInviting ? "손을 내밀고 기다리는 중…" : "길게 눌러 산책 초대하기", systemImage: "hand.raised.fill")
                    .font(.headline.weight(.black))
                    .foregroundStyle(TrainingPalette.ink)
                    .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .contentShape(Capsule())
            .onLongPressGesture(
                minimumDuration: 0.9,
                maximumDistance: 28,
                pressing: updateInvitationPress,
                perform: acceptWalkInvitation
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("오소에게 산책 신청하기")
            .accessibilityHint("길게 누르면 오소와 산책을 시작합니다")
            .accessibilityAction(named: "산책 시작") {
                acceptWalkInvitation()
            }
        }
        .padding(22)
        .trainingPanel()
    }

    private var walkingContent: some View {
        VStack(spacing: 18) {
            Label("서로의 걸음을 맞추는 중이에요", systemImage: "heart.fill")
                .font(.title2.weight(.black))
                .foregroundStyle(TrainingPalette.coral)

            if let startDate = walkSessionManager.startDate {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let duration = context.date.timeIntervalSince(startDate)
                    VStack(spacing: 13) {
                        Text(Self.durationText(duration))
                            .font(.system(size: 52, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(TrainingPalette.ink)
                            .contentTransition(.numericText())
                            .accessibilityLabel("함께 걸은 시간 \(Self.durationText(duration))")

                        HStack(spacing: 9) {
                            ForEach(0..<3, id: \.self) { index in
                                Image(systemName: index < connectionStep(for: duration) ? "heart.fill" : "heart")
                                    .foregroundStyle(index < connectionStep(for: duration)
                                        ? TrainingPalette.coral
                                        : TrainingPalette.ink.opacity(0.22))
                            }
                        }
                        .font(.title3.weight(.black))

                        Text(walkingMessage(for: duration))
                            .font(.subheadline.weight(.bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(TrainingPalette.ink.opacity(0.7))
                    }
                }
            }

            Text("화면을 보지 않아도 괜찮아요. 함께 걷는 시간이 교감이 돼요")
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(TrainingPalette.ink.opacity(0.62))

            Button(role: .destructive) {
                walkSessionManager.endWalk()
            } label: {
                Label("오늘 산책 마무리하기", systemImage: "checkmark.circle.fill")
                    .font(.headline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .background(TrainingPalette.coral, in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.85), lineWidth: 3) }
            .shadow(color: TrainingPalette.ink.opacity(0.2), radius: 0, y: 5)
        }
        .padding(22)
        .trainingPanel()
    }

    private var completedContent: some View {
        WalkCompletionView(
            duration: walkSessionManager.completedDuration,
            intimacyReward: walkSessionManager.earnedIntimacy,
            onComplete: walkSessionManager.reset
        )
    }

    static func durationText(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }

        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func updateInvitationPress(_ isPressing: Bool) {
        isInviting = isPressing
        withAnimation(.linear(duration: isPressing ? 0.9 : 0.16)) {
            invitationProgress = isPressing ? 1 : 0
        }
    }

    private func acceptWalkInvitation() {
        guard walkSessionManager.state == .idle else { return }
        isInviting = false
        invitationProgress = 0
        walkSessionManager.startWalk()
    }

    private func connectionStep(for duration: TimeInterval) -> Int {
        switch duration {
        case ..<8: 0
        case ..<25: 1
        case ..<60: 2
        default: 3
        }
    }

    private func walkingMessage(for duration: TimeInterval) -> String {
        switch connectionStep(for: duration) {
        case 0: "오소가 당신의 걸음을 살펴보고 있어요"
        case 1: "나란히 걷는 걸음이 조금씩 편안해져요"
        case 2: "오소가 당신의 속도에 자연스럽게 맞추고 있어요"
        default: "같이 걷는 이 시간을 오소가 마음에 담고 있어요"
        }
    }
}
