import SwiftUI

struct PetCamHandTrainingIntroOverlay: View {
    let monthlyTrainingCount: Int
    let onStartTapped: () -> Void
    let onDismissTapped: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .contentShape(Rectangle())

            VStack(spacing: 0) {
                header

                Text("간식을 꾹 눌러 내민 채 ‘손’이라고 불러보세요. 양파카가 앞발을 내밀고 간식을 먹을 거예요.")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 28)

                Button(action: onStartTapped) {
                    Text("튜토리얼 시작하기")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 64)
                        .background(Color.black.opacity(0.90), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 28)
                .accessibilityHint("양파카와 손 내밀기 훈련을 시작합니다")
            }
            .padding(.horizontal, 28)
            .padding(.top, 30)
            .padding(.bottom, 34)
            .background(
                Color(uiColor: .systemGray6),
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 38,
                    topTrailingRadius: 38
                )
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("손 내밀기 훈련 안내")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 64, height: 64)
                .background(.white.opacity(0.88), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("손 내밀기")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.primary)

                Text("이번 달에 \(monthlyTrainingCount)번 훈련했어요")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 2)

            Spacer(minLength: 8)

            Button(action: onDismissTapped) {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("훈련 안내 닫기")
        }
    }

}

#Preview {
    ZStack {
        Color.gray
        PetCamHandTrainingIntroOverlay(
            monthlyTrainingCount: 13,
            onStartTapped: {},
            onDismissTapped: {}
        )
    }
}
