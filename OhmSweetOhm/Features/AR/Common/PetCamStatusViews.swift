import SwiftUI

struct PetCamTranscriptView: View {
    let text: String

    var body: some View {
        Group {
            if !text.isEmpty {
                Text(text)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(OSOColors.Text.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(height: 90, alignment: .center)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: text)
    }
}

struct PetCamListeningGradientView: View {
    let isActive: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            LinearGradient(
                stops: [
                    .init(
                        color: startColor.opacity(0),
                        location: 0
                    ),
                    .init(
                        color: endColor,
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
        .transaction { transaction in
            transaction.animation = nil
        }
    }

    private var startColor: Color {
        isActive ? OSOColors.Gradient.listeningStart : .white
    }

    private var endColor: Color {
        isActive ? OSOColors.Gradient.listeningEnd : .white
    }
}
