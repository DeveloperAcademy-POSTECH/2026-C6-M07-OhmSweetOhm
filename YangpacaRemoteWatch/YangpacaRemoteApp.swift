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
                ForEach(ShowcaseButton.allCases, id: \.rawValue) { button in
                    Button(button.title) { remote.send(button) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(remote.isSending)
                        .accessibilityIdentifier("remote-\(button.rawValue)")
                }
            }
            .padding(.horizontal, 4)
        }
        .background(.black)
    }
}
