import SwiftUI

struct PetCamHandTrainingOverlay: View {
    let phase: PetCamHandTrainingPhase
    let handPoint: CGPoint?
    let snack: PetCamSnack
    let hintLevel: Int

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let handPoint {
                    let position = CGPoint(
                        x: handPoint.x * geometry.size.width,
                        y: (1 - handPoint.y) * geometry.size.height
                    )

                    if phase == .tracking || phase == .pawOffered {
                        Circle()
                            .stroke(
                                phase == .pawOffered
                                    ? OSOColors.Orange.main.opacity(0.95)
                                    : .white.opacity(0.72),
                                lineWidth: phase == .pawOffered ? 4 : 2
                            )
                            .frame(width: 96, height: 96)
                            .shadow(
                                color: OSOColors.Orange.main.opacity(0.5),
                                radius: phase == .pawOffered ? 14 : 0
                            )
                            .position(position)
                    }

                    if phase == .tracking || phase == .pawOffered || phase == .success {
                        Image(snack.assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 54, height: 54)
                            .shadow(
                                color: OSOColors.Orange.main.opacity(0.8),
                                radius: phase == .success ? 16 : 10
                            )
                            .position(position)
                            .transition(.scale(scale: 0.35).combined(with: .opacity))
                    }
                }

                VStack(spacing: 14) {
                    Spacer()
                    if phase == .offering && hintLevel > 0 {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 66))
                            .foregroundStyle(.white.opacity(0.65))
                            .shadow(color: .white.opacity(0.5), radius: 12)
                            .symbolEffect(.breathe, options: .repeating)
                    }

                    if let message {
                        Text(message)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(.black.opacity(0.48), in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 175)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: phase)
        .animation(.easeOut(duration: 0.2), value: hintLevel)
        .accessibilityLabel(message ?? "양파카가 간식을 먹고 있어요")
    }

    private var message: String? {
        switch phase {
        case .idle, .success:
            nil
        case .offering:
            switch hintLevel {
            case 0: "양파카가 먼저 앞발을 내밀었어요"
            case 1: "양파카와 손을 마주 대볼까요?"
            default: "카메라에 빈 손바닥을 보여주세요"
            }
        case .tracking:
            "손 위의 간식을 양파카가 발견했어요"
        case .pawOffered:
            "양파카가 앞발을 내밀었어요"
        }
    }
}
