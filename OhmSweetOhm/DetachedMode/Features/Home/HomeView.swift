import SwiftUI

struct HomeView: View {
    var onShowWishlistEyes: (String) -> Void = { _ in }
    var onShowEyes: () -> Void = {}
    var onStartFreeInteraction: () -> Void = {}
    var onStartWatchControl: () -> Void = {}
    var onStartStep1: () -> Void = {}
    var onReset: () -> Bool = { false }
    var onShowOnboarding: () -> Void = {}
    var isStep1Return = false
    var returnPresentationID: UUID?
    var completedWishID: String? = nil
    @EnvironmentObject private var memoryStore: MemoryStore
    @EnvironmentObject private var device: DeviceConnectionManager
    @State private var showsConnection = false
    @State private var showsSettings = false

    var body: some View {
        NavigationStack {
            DetachedHomePresentation(store: memoryStore, returnPresentationID: returnPresentationID, isStep1Return: isStep1Return,
                connectedDeviceName: connectedName,
                onConnectDeviceRequested: { showsConnection = true },
                onEnterAttachedMode: onShowEyes,
                onStartWatchControl: onStartWatchControl,
                onStartFreeInteraction: onStartFreeInteraction,
                onStartStep1: onStartStep1,
                onEnterWishlistMode: onShowWishlistEyes,
                onOpenHostSettings: { showsSettings = true }, onReset: onReset, onShowOnboarding: onShowOnboarding, completedWishID: completedWishID)
                .toolbar(.hidden, for: .navigationBar)
                .preferredColorScheme(.light)
                .sheet(isPresented: $showsConnection) {
                    NavigationStack { ConnectionView(manager: device) }
                }
                .sheet(isPresented: $showsSettings) {
                    HomeSettingsView(onReset: onReset)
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
