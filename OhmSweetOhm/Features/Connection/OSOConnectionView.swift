import SwiftUI

struct OSOConnectionView: View {
    @ObservedObject var manager: OSODeviceConnectionManager

    private var actionTitle: String {
        switch manager.state {
        case .idle, .failed: "ESP32 연결"
        case .ready: "연결 해제"
        case .disconnecting: "연결 해제 중"
        default: "연결 취소"
        }
    }

    private var isDisconnecting: Bool {
        if case .disconnecting = manager.state { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 24)

            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 48))
                .foregroundStyle(manager.state.isReady ? .green : .orange)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("양파카 부착 모드")
                    .font(.title.bold())
                Text(manager.state.buttonTitle)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("connection-status")
            }

            Button(actionTitle, action: manager.toggleConnection)
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.large)
                .disabled(isDisconnecting)
                .accessibilityIdentifier("esp32-connection")

            if let error = manager.writeErrorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            VStack(spacing: 12) {
                Image(systemName: "rectangle.landscape.rotate")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                Text("휴대폰을 가로로 돌리면\n양파카의 눈이 나타나요")
                    .font(.headline)
                Text("ESP32의 전원을 켜고 가까이에서 연결해 주세요.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 16)

            Spacer(minLength: 24)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .safeAreaPadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
        .accessibilityIdentifier("attachment-connection-screen")
    }
}
