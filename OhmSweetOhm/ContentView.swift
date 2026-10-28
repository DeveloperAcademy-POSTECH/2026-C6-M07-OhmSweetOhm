import SwiftUI

struct ContentView: View {
    @StateObject private var farmScene = OSOHomeModelView.SceneStore()
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController
    @EnvironmentObject private var careStore: OSOAlpacaStateStore
    @EnvironmentObject private var interaction: OSOInteractionService
    @EnvironmentObject private var notifications: OSOCareNotificationService

    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.width > geometry.size.height {
                    OSOEmotionControlView()
                } else {
                    OSOHomeView(safeAreaInsets: geometry.safeAreaInsets)
                }
            }
            .onReceive(deviceConnectionManager.carrotEvents) { signal in
                OSOHardwareSnackReaction.receive(
                    signal, attached: geometry.size.width > geometry.size.height,
                    active: scenePhase == .active,
                    connected: deviceConnectionManager.state.isReady, store: careStore)
            }
        }
        .environmentObject(farmScene)
        .task {
            updateRestingEmotion()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else {
                interaction.stop()
                return
            }
            await notifications.refreshAuthorization()
            await notifications.synchronize(state: careStore.state)
            while !Task.isCancelled {
                careStore.refresh()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .onChange(of: careStore.state.hunger.state) { _, _ in updateRestingEmotion() }
        .onChange(of: careStore.careReactionID) { _, _ in
            presentationController.presentCareEmotion(.happy, fromHardware: careStore.careReactionIsHardware)
        }
        .onChange(of: careStore.state) { _, state in
            Task { await notifications.synchronize(state: state) }
        }
        .onChange(of: deviceConnectionManager.state.isReady) { _, isReady in
            if isReady {
                deviceConnectionManager.sendEmotion(presentationController.displayedEmotion)
            }
        }
    }

    private func updateRestingEmotion() {
        let emotion: OSOEmotion = switch careStore.state.hunger.state {
        case .full: .happy
        case .normal: .idle
        case .hungry: .disappointed
        }
        presentationController.setRestingEmotion(emotion)
    }
}

#Preview {
    let store = OSOAlpacaStateStore(repository: try! OSOCareRepository(inMemory: true))
    ContentView()
        .environmentObject(OSODeviceConnectionManager())
        .environmentObject(OSOEmotionPresentationController())
        .environmentObject(store)
        .environmentObject(OSOInteractionService(store: store))
        .environmentObject(OSOCareNotificationService())
}
