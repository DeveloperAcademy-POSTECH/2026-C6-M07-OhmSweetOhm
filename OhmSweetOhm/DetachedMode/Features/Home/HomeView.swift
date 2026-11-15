import SwiftUI

struct HomeView: View {
    var onShowWishlistEyes: (String) -> Void = { _ in }
    var onShowEyes: () -> Void = {}
    var onStartStep1: () -> Void = {}
    var onPreviewEyes: () -> Void = {}
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    var isStep1Return = false
    var returnPresentationID: UUID?
    var completedWishID: String? = nil
    @EnvironmentObject private var memoryStore: MemoryStore
    @EnvironmentObject private var device: DeviceConnectionManager
    @AppStorage(AppPreferences.demoConnectionKey) private var demoConnected = false
    @State private var showsConnection = false
    @State private var showsSettings = false
    @State private var requestsDebugLandscape = false

    var body: some View {
        NavigationStack {
            DetachedHomePresentation(store: memoryStore, returnPresentationID: returnPresentationID, isStep1Return: isStep1Return,
                connectedDeviceName: connectedName,
                onConnectDeviceRequested: { showsConnection = true },
                onEnterAttachedMode: onShowEyes,
                onStartStep1: onStartStep1,
                onEnterWishlistMode: onShowWishlistEyes,
                onOpenHostSettings: { showsSettings = true }, onReset: onReset, onShowOnboarding: onShowOnboarding, completedWishID: completedWishID)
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
        #if DAYTIME
        if demoConnected { return "양파카" }
        #endif
        if case let .ready(deviceName) = device.state { return deviceName }
        return nil
    }
}

#Preview {
    HomeView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(MemoryStore())
}
