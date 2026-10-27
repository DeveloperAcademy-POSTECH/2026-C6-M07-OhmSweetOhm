//
//  OhmSweetOhmApp.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

@main
struct OhmSweetOhmApp: App {
    @UIApplicationDelegateAdaptor(OSOAppDelegate.self) private var appDelegate
    @StateObject private var deviceConnectionManager: OSODeviceConnectionManager
    @StateObject private var emotionPresentationController: OSOEmotionPresentationController
    @StateObject private var alpacaStateStore: OSOAlpacaStateStore
    @StateObject private var interactionService: OSOInteractionService
    @StateObject private var careNotifications = OSOCareNotificationService()
    @State private var showsSplash = true

    init() {
        let deviceConnectionManager = OSODeviceConnectionManager()
        let store = OSOCarePreview.makeStore() ?? OSOAlpacaStateStore()
        _alpacaStateStore = StateObject(wrappedValue: store)
        _interactionService = StateObject(wrappedValue: OSOInteractionService(store: store))
        _deviceConnectionManager = StateObject(wrappedValue: deviceConnectionManager)
        _emotionPresentationController = StateObject(
            wrappedValue: OSOEmotionPresentationController(
                onEmotionRequested: { [weak deviceConnectionManager] emotion in
                    guard deviceConnectionManager?.state.isReady == true else { return }
                    deviceConnectionManager?.sendEmotion(emotion)
                }
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Keep the same home scene mounted while the splash covers it,
                // so RealityKit can load and install its models during playback.
                ContentView()
                    .allowsHitTesting(!showsSplash)
                    .accessibilityHidden(showsSplash)

                if showsSplash {
                    OSOSplashView {
                        showsSplash = false
                    }
                }
            }
                .statusBarHidden(showsSplash)
                .environmentObject(deviceConnectionManager)
                .environmentObject(emotionPresentationController)
                .environmentObject(alpacaStateStore)
                .environmentObject(interactionService)
                .environmentObject(careNotifications)
        }
    }
}
