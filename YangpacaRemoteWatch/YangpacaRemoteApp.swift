import SwiftUI

@main
struct YangpacaRemoteApp: App {
    @StateObject private var remote = WatchRemoteModel()

    var body: some Scene {
        WindowGroup { RemoteButtonsView(remote: remote) }
    }
}

struct RemoteButtonsView: View {
    @ObservedObject var remote: WatchRemoteModel
    @Environment(\.scenePhase) private var scenePhase
    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]
    private let buttons: [ShowcaseButton] = [
        .greeting, .walk, .nod, .disappointed, .offerHand,
        .carrot, .eatingSound, .happy, .dance, .takePhoto,
        .questioned, .angry, .surprised
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Label(remote.connectionStatus, systemImage: "applewatch.radiowaves.left.and.right")
                    .font(.footnote)
                    .accessibilityIdentifier("remote-connection-status")
                Button("페어링 테스트") { remote.send(.pairingTest) }
                    .disabled(remote.isSending)
                    .accessibilityIdentifier("remote-pairing-test")
                Button("즉시 취소", role: .destructive) { remote.send(.cancel) }
                    .accessibilityIdentifier("remote-cancel")
                if let message = remote.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(remote.hasError ? .orange : .secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("remote-status")
                }
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(buttons, id: \.rawValue) { button in
                        Button { remote.send(button) } label: {
                            VStack(spacing: 3) {
                                Text(button.title)
                                if remote.activeButton == button {
                                    Label("실행 중", systemImage: "waveform")
                                        .font(.caption2)
                                }
                            }
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(remote.activeButton == button ? .green : .gray)
                        .accessibilityValue(remote.activeButton == button ? "실행 중" : "대기")
                        .accessibilityAddTraits(remote.activeButton == button ? .isSelected : [])
                        .disabled(remote.isSending)
                        .accessibilityIdentifier("remote-\(button.rawValue)")
                    }
                }
                Toggle("인터렉션 모드", isOn: Binding(
                    get: { remote.interactionModeEnabled },
                    set: { remote.setInteractionMode($0) }
                ))
                .disabled(remote.isSending)
                .accessibilityIdentifier("remote-interaction-mode-toggle")
            }
            .padding(.horizontal, 4)
        }
        .background(.black)
        .onAppear { remote.refreshInteractionMode() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { remote.refreshInteractionMode() }
        }
    }
}
