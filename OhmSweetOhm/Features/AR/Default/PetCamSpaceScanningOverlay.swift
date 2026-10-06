import SwiftUI

struct PetCamSpaceScanningOverlay: View {
    @State private var scanProgress: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                VStack(spacing: 0) {
                    Spacer()

                    scanningReticle
                        .frame(
                            width: min(geometry.size.width * 0.68, 300),
                            height: min(geometry.size.width * 0.44, 194)
                        )

                    Spacer()

                    VStack(spacing: 7) {
                        Text("주변을 천천히 비춰주세요")
                            .font(.system(size: 18, weight: .bold))

                        Text("바닥을 인식하면 양파카가 나타나요")
                            .font(.system(size: 14, weight: .medium))
                            .opacity(0.78)
                    }
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 17)
                    .background(.black.opacity(0.46), in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(.white.opacity(0.24), lineWidth: 1)
                    }
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom + 34, 54))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("주변을 천천히 비춰 바닥을 인식해 주세요")
        .onAppear {
            scanProgress = 0
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
                scanProgress = 1
            }
        }
    }

    private var scanningReticle: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height

            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        .white.opacity(0.72),
                        style: StrokeStyle(lineWidth: 2, dash: [10, 9])
                    )

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, OSOColors.Orange.main, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 3)
                    .shadow(color: OSOColors.Orange.main.opacity(0.8), radius: 8)
                    .offset(y: (-height * 0.38) + (height * 0.76 * scanProgress))

                Image(systemName: "viewfinder")
                    .font(.system(size: min(width, height) * 0.30, weight: .light))
                    .foregroundStyle(.white.opacity(0.42))
            }
        }
    }
}

#Preview {
    ZStack {
        Color.gray
        PetCamSpaceScanningOverlay()
    }
}
