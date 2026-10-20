import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height {
                OSOEmotionControlView()
            } else {
                OSOConnectionView(manager: deviceConnectionManager)
            }
        }
        .ignoresSafeArea()
        .task {
            OSOInterfaceOrientationCoordinator.shared.enableRotation()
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
        .environmentObject(OSODeviceConnectionManager())
        .environmentObject(OSOEmotionPresentationController())
}
