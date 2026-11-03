import SwiftUI

struct InteractionRewardView: View {
    let summary: InteractionRewardSummary
    var onClose: () -> Void
    var onOpenRefrigerator: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let height = min(780, geometry.size.height - 32)
            ZStack {
                Color.black.opacity(0.70).ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 24) {
                        SeedRewardIllustration()
                            .frame(height: height * 0.29)
                            .padding(.top, 20)

                        Text(summary.earned.isEmpty ? "함께한 시간을\n기억했어요" : "\(summary.earned.count)개의 씨앗을\n얻었어요")
                            .font(.system(size: 30, weight: .bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Colors.Text.onColor)
                            .accessibilityIdentifier("interaction-reward-count")

                        Spacer(minLength: 8)

                        Text(snackMessage)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Colors.Text.onColor)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 14) {
                            ForEach([SnackKind.carrot, .onion, .hay], id: \.self) { snack in
                                let count = summary.count(of: snack)
                                if count > 0 {
                                    Image(snack.assetName)
                                        .resizable()
                                        .scaledToFit()
                                        .padding(8)
                                        .frame(width: 74, height: 74)
                                        .background(Colors.speechBackground, in: Circle())
                                        .overlay(alignment: .bottomTrailing) {
                                            Text("x\(count)")
                                                .font(.system(size: 17, weight: .heavy, design: .rounded))
                                                .foregroundStyle(Colors.Orange.main)
                                                .padding(3)
                                                .background(.white, in: Capsule())
                                        }
                                        .accessibilityLabel("\(snack.title) \(count)개")
                                }
                            }
                        }

                        Spacer(minLength: 8)

                        Button("간식에 담긴 기억 보기", action: onOpenRefrigerator)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Colors.Text.onColor)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(Colors.Text.primary, in: Capsule())
                            .accessibilityIdentifier("interaction-reward-open-refrigerator")
                    }
                    .padding(24)
                    .frame(minHeight: height)
                }
                .scrollIndicators(.hidden)
                .frame(width: min(420, geometry.size.width - 32), height: height)
                .background {
                    LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .clipShape(RoundedRectangle(cornerRadius: 38))
                .overlay(alignment: .topTrailing) {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .padding(12)
                    .accessibilityLabel("닫고 홈으로 돌아가기")
                    .accessibilityIdentifier("interaction-reward-close")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("interaction-reward-screen")
    }

    private var snackMessage: String {
        if !summary.eaten.isEmpty { return "조금 전 \(summary.eaten.count)개의 간식을 먹었어요" }
        if !summary.earned.isEmpty { return "조금 전 \(summary.earned.count)개의 간식을 얻었어요" }
        return "양파카와 다시 교감하며 간식을 모아보세요"
    }
}

struct SeedRewardIllustration: View {
    var showsStone = false
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    for index in 0..<12 {
                        let angle = Double(index) * .pi / 6
                        var ray = Path()
                        ray.move(to: center)
                        let radius = min(size.width, size.height) * 0.65
                        ray.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
                        ray.addLine(to: CGPoint(x: center.x + cos(angle + 0.2) * radius, y: center.y + sin(angle + 0.2) * radius))
                        ray.closeSubpath()
                        context.fill(ray, with: .radialGradient(Gradient(colors: [.yellow.opacity(0.65), .clear]),
                                                              center: center, startRadius: 4, endRadius: radius))
                    }
                }
                if showsStone {
                    Ellipse()
                        .fill(LinearGradient(colors: [Color(white: 0.66), Color(white: 0.40), Color(white: 0.52)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: geometry.size.height * 0.85, height: geometry.size.height * 0.62)
                        .rotationEffect(.degrees(-22))
                        .shadow(color: .black.opacity(0.28), radius: 8, y: 12)
                } else {
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 0.65, green: 0.30, blue: 0.12),
                                                  Color(red: 0.25, green: 0.08, blue: 0.025),
                                                  Color(red: 0.52, green: 0.22, blue: 0.09)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: geometry.size.height * 0.43, height: geometry.size.height * 0.78)
                    .overlay {
                        Ellipse()
                            .stroke(Color(red: 0.23, green: 0.06, blue: 0.01).opacity(0.75), lineWidth: 5)
                            .frame(width: geometry.size.height * 0.12)
                            .padding(.vertical, 12)
                    }
                    .rotationEffect(.degrees(28))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 12)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
