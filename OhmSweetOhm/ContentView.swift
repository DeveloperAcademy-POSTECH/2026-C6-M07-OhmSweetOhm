import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController

    var body: some View {
        EmotionControlView()
            .onReceive(deviceConnectionManager.carrotEvents) { _ in
                guard scenePhase == .active, deviceConnectionManager.state.isReady else { return }
                // ESP32 already performs the body motion; do not echo it back.
                presentationController.presentCareEmotion(.happy, fromHardware: true)
            }
            .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
                if isReady {
                    deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
                }
            }
    }
}

#Preview {
    ContentView()
        .environmentObject(DeviceConnectionManager())
        .environmentObject(EmotionPresentationController())
}
