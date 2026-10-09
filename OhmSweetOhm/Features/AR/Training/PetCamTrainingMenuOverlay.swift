import SwiftUI

enum PetCamTrainingAction: String, CaseIterable, Identifiable {
    case callName
    case wink
    case walk
    case extendHand
    case turnAround

    var id: Self { self }

    var title: String {
        switch self {
        case .callName: "이름 부르기"
        case .wink: "윙크하기"
        case .walk: "산책하기"
        case .extendHand: "손 내밀기"
        case .turnAround: "뒤돌기"
        }
    }

    var accessibilityHint: String {
        "양파카에게 \(title) 동작을 요청합니다"
    }
}

struct PetCamTrainingMenuOverlay: View {
    let selectedAction: PetCamTrainingAction?
    let onActionTapped: (PetCamTrainingAction) -> Void
    let onDismissTapped: () -> Void

    private let angles: [Double] = [-65, -32, 0, 32, 65]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let center = CGPoint(
                x: size.width * 0.43,
                y: size.height * 0.50
            )
            let radius = min(size.width * 0.36, size.height * 0.20)

            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onDismissTapped)

                Path { path in
                    path.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(-70),
                        endAngle: .degrees(70),
                        clockwise: false
                    )
                }
                .stroke(
                    .white.opacity(0.24),
                    style: StrokeStyle(
                        lineWidth: 12,
                        lineCap: .round
                    )
                )
                .allowsHitTesting(false)

                ForEach(Array(PetCamTrainingAction.allCases.enumerated()), id: \.element) { index, action in
                    actionButton(action)
                        .position(
                            position(
                                center: center,
                                radius: radius,
                                angle: angles[index]
                            )
                        )
                }
            }
        }
        .ignoresSafeArea()
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("양파카 훈련 메뉴")
    }

    private func actionButton(_ action: PetCamTrainingAction) -> some View {
        Button {
            onActionTapped(action)
        } label: {
            Text(action.title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(height: 54)
                .background(
                    selectedAction == action
                        ? .white.opacity(0.48)
                        : .white.opacity(0.32),
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .stroke(.white.opacity(0.20), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.title)
        .accessibilityHint(action.accessibilityHint)
    }

    private func position(
        center: CGPoint,
        radius: CGFloat,
        angle: Double
    ) -> CGPoint {
        let radians = CGFloat(angle * .pi / 180)
        return CGPoint(
            x: center.x + (radius * cos(radians)),
            y: center.y + (radius * sin(radians))
        )
    }
}

#Preview {
    ZStack {
        Color.gray
        PetCamTrainingMenuOverlay(
            selectedAction: .walk,
            onActionTapped: { _ in },
            onDismissTapped: {}
        )
    }
}
