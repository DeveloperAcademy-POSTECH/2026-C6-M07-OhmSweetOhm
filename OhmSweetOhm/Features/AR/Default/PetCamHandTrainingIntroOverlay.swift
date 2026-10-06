import SwiftUI

struct PetCamHandTrainingIntroOverlay: View {
    let monthlyTrainingCount: Int
    let onStartTapped: () -> Void
    let onDismissTapped: () -> Void

    private let guideRows: [(icon: String, text: String)] = [
        ("pawprint.fill", "양파카가 먼저 앞발을 내밀어요"),
        ("hand.raised.fill", "카메라에 손바닥을 보여주세요"),
        ("hand.tap.fill", "손을 마주 대면 훈련에 성공해요"),
        ("carrot.fill", "성공하면 간식으로 칭찬해보세요")
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .contentShape(Rectangle())

            VStack(spacing: 0) {
                header

                guideList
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
                .accessibilityHint("손 내밀기 훈련을 시작합니다")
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

    private var guideList: some View {
        VStack(spacing: 0) {
            ForEach(Array(guideRows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 10) {
                    Image(systemName: row.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22)

                    Text(row.text)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 0)
                }
                .frame(minHeight: 58)

                if index < guideRows.count - 1 {
                    Divider()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 28))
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
