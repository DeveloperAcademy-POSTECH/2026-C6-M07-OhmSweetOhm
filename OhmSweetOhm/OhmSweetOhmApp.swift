//
//  OhmSweetOhmApp.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI
import UserNotifications

@main
struct OhmSweetOhmApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var deviceConnectionManager: DeviceConnectionManager
    @StateObject private var emotionPresentationController: EmotionPresentationController

    init() {
        let deviceConnectionManager = DeviceConnectionManager()
        _deviceConnectionManager = StateObject(wrappedValue: deviceConnectionManager)
        _emotionPresentationController = StateObject(
            wrappedValue: EmotionPresentationController(
                onEmotionRequested: { [weak deviceConnectionManager] emotion in
                    guard deviceConnectionManager?.state.isReady == true else { return }
                    deviceConnectionManager?.sendEmotion(emotion)
                }
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(deviceConnectionManager)
                .environmentObject(emotionPresentationController)
                .task {
                    updateOrientation()
                    // Cancel reminders scheduled by the removed farm features.
                    let center = UNUserNotificationCenter.current()
                    let identifiers = ["care.harvest", "care.hunger"]
                    center.removePendingNotificationRequests(withIdentifiers: identifiers)
                    center.removeDeliveredNotifications(withIdentifiers: identifiers)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { updateOrientation() }
                }
        }
    }

    private func updateOrientation() {
        InterfaceOrientationCoordinator.shared.enableRotation()
    }
}
