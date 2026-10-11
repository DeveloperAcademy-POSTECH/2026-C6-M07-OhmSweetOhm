import SwiftUI

struct OSOEmotionControlView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                ZStack {
                    Color.black
                    OSOAnimatedEyesView(
                        presentationController: presentationController
                    )
                }
                .aspectRatio(874 / 402, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Text("표시 중: \(presentationController.displayedEmotion.title)")
                    .font(.headline)
                    .accessibilityIdentifier("production-emotion-status")

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    ForEach(OSOEmotion.allCases, id: \.rawValue) { emotion in
                        Button(emotion.title) {
                            presentationController.presentEmotion(emotion)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(
                            presentationController.displayedEmotion == emotion
                                ? .orange
                                : .gray
                        )
                        .accessibilityIdentifier("production-emotion-\(emotion.rawValue)")
                    }
                }

                Button(action: deviceConnectionManager.toggleConnection) {
                    Label(
                        deviceConnectionManager.state.buttonTitle,
                        systemImage: deviceConnectionManager.state.isReady
                            ? "antenna.radiowaves.left.and.right.circle.fill"
                            : "antenna.radiowaves.left.and.right"
                    )
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("production-ble-connection")

                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("AI Pet Eyes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }
}

private extension OSOEmotion {
    var title: String {
        switch self {
        case .idle: "Idle"
        case .greeting: "Greeting"
        case .happy: "Happy"
        case .surprised: "Surprised"
        case .questioned: "Questioned"
        case .disappointed: "Disappointed"
        case .angry: "Angry"
        }
    }
}
