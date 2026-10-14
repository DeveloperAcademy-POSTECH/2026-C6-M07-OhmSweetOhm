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

                    if phase == .success {
                        Circle()
                            .stroke(OSOColors.Orange.main.opacity(0.9), lineWidth: 5)
                            .frame(width: 110, height: 110)
                            .shadow(color: OSOColors.Orange.main, radius: 18)
                            .position(position)
                            .transition(.scale(scale: 0.35).combined(with: .opacity))
                    }
                }

                VStack(spacing: 14) {
                    Spacer()
                    if phase == .offering && hintLevel >= 3 {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 78))
                            .foregroundStyle(.white.opacity(0.38))
                            .shadow(color: .white.opacity(0.3), radius: 12)
                            .symbolEffect(.breathe, options: .repeating)
                    }

                    if phase == .mastered {
                        VStack(spacing: 6) {
                            Text("새로운 약속이 생겼어요")
                                .font(.system(size: 17, weight: .medium))
                            Text("🐾 손")
                                .font(.system(size: 27, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 18)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 22))
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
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
        .accessibilityLabel(
            phase == .mastered
                ? "새로운 약속이 생겼어요, 손"
                : "양파카가 손을 내밀고 기다리고 있어요"
        )
    }
}
