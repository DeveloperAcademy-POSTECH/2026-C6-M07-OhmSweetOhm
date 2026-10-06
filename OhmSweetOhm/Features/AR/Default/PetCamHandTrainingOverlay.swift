import SwiftUI

struct PetCamHandTrainingOverlay: View {
    let phase: PetCamHandTrainingPhase
    let handPoint: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if phase == .tracking, let handPoint {
                    trackingConnection(
                        handPoint: CGPoint(
                            x: handPoint.x * geometry.size.width,
                            y: (1 - handPoint.y) * geometry.size.height
                        ),
                        size: geometry.size
                    )
                }

                if phase == .success {
                    highFiveCelebration
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(OSOColors.Orange.main.opacity(0.10))
                        .transition(.scale(scale: 0.55).combined(with: .opacity))
                }

                VStack(spacing: 14) {
                    Spacer()

                    if phase == .silhouette || phase == .explicitGuide {
                        handSilhouette
                    }

                    if phase == .explicitGuide {
                        cameraHint
                    }

                    if let message {
                        Text(message)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 48)
                            .background(.black.opacity(0.38), in: Capsule())
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    Spacer()
                        .frame(height: geometry.size.height * 0.13)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: phase)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message ?? "양파카가 손을 바라보고 있어요")
    }

    private var message: String? {
        switch phase {
        case .offering: "오소가 손을 내밀었어요"
        case .silhouette: "손을 마주 대볼까요?"
        case .explicitGuide: "카메라에 손바닥을 보여주세요"
        case .success: "오소와 손이 닿았어요!"
        case .idle, .tracking: nil
        }
    }

    private var handSilhouette: some View {
        Image(systemName: "hand.raised.fill")
            .font(.system(size: 94, weight: .regular))
            .foregroundStyle(.white.opacity(0.38))
            .overlay {
                Image(systemName: "hand.raised")
                    .font(.system(size: 94, weight: .regular))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .shadow(color: .white.opacity(0.28), radius: 14)
    }

    private var cameraHint: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .symbolEffect(.breathe, options: .repeating)
            Image(systemName: "arrow.right")
            Image(systemName: "camera.fill")
        }
        .font(.system(size: 22, weight: .semibold))
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 16)
        .frame(height: 42)
        .background(.black.opacity(0.28), in: Capsule())
    }

    private func trackingConnection(
        handPoint: CGPoint,
        size: CGSize
    ) -> some View {
        let pawPoint = CGPoint(x: size.width * 0.42, y: size.height * 0.51)

        return ZStack {
            Path { path in
                path.move(to: pawPoint)
                path.addLine(to: handPoint)
            }
            .stroke(
                OSOColors.Orange.main.opacity(0.85),
                style: StrokeStyle(
                    lineWidth: 4,
                    lineCap: .round,
                    dash: [6, 10]
                )
            )
            .shadow(color: OSOColors.Orange.main, radius: 8)

            Image(systemName: "pawprint.fill")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(OSOColors.Orange.main)
                .padding(13)
                .background(.white.opacity(0.88), in: Circle())
                .shadow(color: OSOColors.Orange.main.opacity(0.8), radius: 14)
                .symbolEffect(.breathe, options: .repeating)
                .position(pawPoint)

            Image(systemName: "hand.raised.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.white)
                .padding(16)
                .background(OSOColors.Orange.main.opacity(0.78), in: Circle())
                .overlay {
                    Circle().stroke(.white, lineWidth: 3)
                }
                .shadow(color: OSOColors.Orange.main, radius: 18)
                .position(handPoint)
        }
        .transition(.opacity)
    }

    private var highFiveCelebration: some View {
        ZStack {
            Circle()
                .stroke(OSOColors.Orange.main.opacity(0.45), lineWidth: 8)
                .frame(width: 230, height: 230)
                .symbolEffect(.pulse, options: .repeating)

            Image(systemName: "sparkles")
                .font(.system(size: 190, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .symbolEffect(.wiggle, options: .repeating)

            HStack(spacing: -8) {
                Image(systemName: "pawprint.fill")
                    .foregroundStyle(OSOColors.Orange.main)
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.white)
            }
            .font(.system(size: 70, weight: .bold))
            .padding(26)
            .background(.black.opacity(0.34), in: Circle())
            .overlay {
                Circle().stroke(.white.opacity(0.9), lineWidth: 4)
            }
            .shadow(color: OSOColors.Orange.main, radius: 24)
            .symbolEffect(.bounce, value: phase)
        }
    }
}
