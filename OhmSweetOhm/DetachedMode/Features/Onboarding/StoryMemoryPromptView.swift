import SwiftUI

struct StoryMemoryPromptView: View {
    var onClose: () -> Void
    var onOpenHistory: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let height = min(480, geometry.size.height * 0.68)
            ZStack {
                Color.black.opacity(0.70).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24) {
                        Text("방금 양파카가 먹은\n당근에는 우리가 나눈\n이야기가 담겨있어요")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 36)
                            .accessibilityIdentifier("story-memory-message")

                        Spacer(minLength: 0)

                        Image("SnackCarrot")
                            .resizable()
                            .scaledToFit()
                            .padding(14)
                            .frame(width: 100, height: 100)
                            .background(Colors.speechBackground, in: Circle())
                            .overlay(alignment: .bottomTrailing) {
                                Text("x1")
                                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Colors.Orange.main)
                                    .padding(3)
                                    .background(.white, in: Capsule())
                            }
                            .accessibilityLabel("당근 1개")

                        Spacer(minLength: 0)

                        Button(action: onOpenHistory) {
                            Text("간식에 담긴 기억보기")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 58)
                                .background(Colors.Text.primary, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("story-memory-open-history")
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: height)
                }
                .scrollIndicators(.hidden)
                .frame(width: min(420, geometry.size.width - 48), height: height)
                .background {
                    LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .clipShape(RoundedRectangle(cornerRadius: 36))
                .overlay(alignment: .topTrailing) {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(12)
                    .accessibilityLabel("닫고 홈으로 돌아가기")
                    .accessibilityIdentifier("story-memory-close")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("story-memory-prompt")
    }
}

#Preview {
    StoryMemoryPromptView(onClose: {}, onOpenHistory: {})
}
