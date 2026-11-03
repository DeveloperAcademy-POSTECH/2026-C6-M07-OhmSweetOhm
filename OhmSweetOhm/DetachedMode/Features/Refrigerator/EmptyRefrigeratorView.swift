import SwiftUI

struct EmptyRefrigeratorView: View {
    var onPlayTogether: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("이런, 간식 창고가 텅텅 비었어요")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Colors.Text.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("양파카의 몸에 부착해 함께하면\n씨앗을 모아 간식을 만들 수 있어요")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Colors.Text.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 24)

            Button(action: onPlayTogether) {
                Text("양파카와 함께 놀러가기")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Colors.Text.onColor)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Colors.Text.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("empty-refrigerator-play")
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(Colors.hintBackground)
                .ignoresSafeArea(.container, edges: .bottom)
        }
        .padding(.horizontal, 12)
        .accessibilityIdentifier("empty-refrigerator-panel")
    }
}
