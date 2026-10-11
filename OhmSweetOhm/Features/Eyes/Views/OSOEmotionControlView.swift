import SwiftUI

struct OSOEmotionControlView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            OSOAnimatedEyesView(
                presentationController: presentationController
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("표시 중: \(presentationController.displayedEmotion.title)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .accessibilityIdentifier("production-emotion-status")

                    Spacer()

                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(.black.opacity(0.62), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("AI Pet 눈 닫기")
                    .accessibilityIdentifier("production-eye-close")
                }

                Spacer(minLength: 0)

                controls
            }
            .safeAreaPadding(12)
        }
        .persistentSystemOverlays(.hidden)
        .accessibilityIdentifier("production-eye-landscape-screen")
        .task {
            OSOInterfaceOrientationCoordinator.shared.enterEyeLandscape()
        }
        .onDisappear {
            OSOInterfaceOrientationCoordinator.shared.restoreAppPortrait()
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(OSOEmotion.allCases, id: \.rawValue) { emotion in
                        Button(emotion.title) {
                            presentationController.presentEmotion(emotion)
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(
                            presentationController.displayedEmotion == emotion
                                ? .orange
                                : .gray.opacity(0.78)
                        )
                        .accessibilityIdentifier("production-emotion-\(emotion.rawValue)")
                    }
                }
            }

            Button(action: deviceConnectionManager.toggleConnection) {
                Image(
                    systemName: deviceConnectionManager.state.isReady
                        ? "antenna.radiowaves.left.and.right.circle.fill"
                        : "antenna.radiowaves.left.and.right"
                )
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .tint(.white)
            .accessibilityLabel(deviceConnectionManager.state.buttonTitle)
            .accessibilityIdentifier("production-ble-connection")
        }
        .padding(8)
        .background(.black.opacity(0.62), in: Capsule())
    }

    private func close() {
        OSOInterfaceOrientationCoordinator.shared.restoreAppPortrait()
        dismiss()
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
