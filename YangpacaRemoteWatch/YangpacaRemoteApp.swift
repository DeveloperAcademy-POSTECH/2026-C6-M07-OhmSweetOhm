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
    private let buttons: [ShowcaseButton] = [
        .greeting, .walk, .nod, .disappointed, .offerHand,
        .carrot, .eatingSound, .happy, .dance, .takePhoto,
        .questioned, .angry, .surprised
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let message = remote.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(remote.hasError ? .orange : .secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("remote-status")
                }
                ForEach(buttons, id: \.rawValue) { button in
                    Button(button.title) { remote.send(button) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(remote.isSending)
                        .accessibilityIdentifier("remote-\(button.rawValue)")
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
