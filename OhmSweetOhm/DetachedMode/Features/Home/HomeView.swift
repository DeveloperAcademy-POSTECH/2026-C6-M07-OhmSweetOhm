import SwiftUI

struct HomeView: View {
    var onShowEyes: () -> Void = {}
    var onPreviewEyes: () -> Void = {}
    var onReset: () -> Bool = { false }
    var returnPresentationID: UUID?
    @EnvironmentObject private var memoryStore: MemoryStore
    @EnvironmentObject private var device: DeviceConnectionManager
    @State private var showsConnection = false
    @State private var showsSettings = false
    @State private var requestsDebugLandscape = false

    var body: some View {
        NavigationStack {
            DetachedHomePresentation(store: memoryStore, returnPresentationID: returnPresentationID,
                connectedDeviceName: connectedName,
                onConnectDeviceRequested: { showsConnection = true },
                onEnterAttachedMode: onShowEyes,
                onOpenHostSettings: { showsSettings = true }, onReset: onReset)
                .toolbar(.hidden, for: .navigationBar)
                .preferredColorScheme(.light)
                .sheet(isPresented: $showsConnection) {
                    NavigationStack { ConnectionView(manager: device) }
                }
                .sheet(isPresented: $showsSettings, onDismiss: {
                    if requestsDebugLandscape {
                        requestsDebugLandscape = false
                        onPreviewEyes()
                    }
                }) {
                    HomeSettingsView(onDebugAttachedMode: { requestsDebugLandscape = true }, onReset: onReset)
                }
                .accessibilityIdentifier("home-screen")
        }
    }

    private var connectedName: String? {
        if case let .ready(deviceName) = device.state { return deviceName }
        return nil
    }
}

#Preview {
    HomeView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(MemoryStore())
}
