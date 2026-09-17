import SwiftUI

struct WalkCompletionView: View {
    let duration: TimeInterval
    let intimacyReward: Int
    let onComplete: () -> Void

    var body: some View {
        VStack(spacing: 17) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 50, weight: .black))
                .foregroundStyle(TrainingPalette.leaf)

            VStack(spacing: 6) {
                Text(completionTitle)
                    .font(.title2.weight(.black))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink)

                Text(WalkView.durationText(duration))
                    .font(.title3.monospacedDigit().weight(.heavy))
                    .foregroundStyle(TrainingPalette.leaf)
            }

            VStack(spacing: 6) {
                Label("오늘의 기억", systemImage: "heart.fill")
                    .font(.caption.weight(.black))
                    .foregroundStyle(TrainingPalette.coral)

                Text(memoryMessage)
                    .font(.subheadline.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink.opacity(0.72))
            }
            .frame(maxWidth: .infinity)
            .padding(15)
            .background(.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            Button("완료", action: onComplete)
                .font(.headline.weight(.black))
                .foregroundStyle(TrainingPalette.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(TrainingPalette.yellow, in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.85), lineWidth: 3) }
                .shadow(color: TrainingPalette.ink.opacity(0.18), radius: 0, y: 5)
        }
        .padding(22)
        .trainingPanel()
    }

    private var completionTitle: String {
        let totalMinutes = Int(duration / 60)
        if totalMinutes > 0 {
            return "오늘 \(totalMinutes)분이나 같이 걸었어!"
        }
        return "오늘도 함께 걸어서 좋았어!"
    }

    private var memoryMessage: String {
        switch duration {
        case ..<60:
            "짧은 걸음이어도 당신이 같이 있어준 걸 알고 있어요"
        case ..<300:
            "오소가 당신 옆에서 걷는 걸 조금 더 편안해해요"
        default:
            intimacyReward > 0
                ? "오래 나란히 걸은 오늘을 오소가 마음에 기억할 거예요"
                : "함께 걸은 오늘이 오소의 마음에 남았어요"
        }
    }
}
