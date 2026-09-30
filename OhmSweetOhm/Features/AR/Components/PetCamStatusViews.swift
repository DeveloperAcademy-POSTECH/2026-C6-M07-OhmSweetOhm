import SwiftUI

struct PetCamTranscriptView: View {
    let text: String

    var body: some View {
        VStack {
            if !text.isEmpty {
                Text(text)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(.black.opacity(0.48), in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(.white.opacity(0.18), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 76)
        .padding(.top, 72)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: text)
    }
}

struct PetCamListeningGradientView: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            LinearGradient(
                stops: [
                    .init(
                        color: Color(
                            red: 220 / 255,
                            green: 220 / 255,
                            blue: 220 / 255
                        )
                        .opacity(0),
                        location: 0
                    ),
                    .init(
                        color: Color(
                            red: 220 / 255,
                            green: 220 / 255,
                            blue: 220 / 255
                        ),
                        location: 1
                    )
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 170)
            .blur(radius: 10)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
