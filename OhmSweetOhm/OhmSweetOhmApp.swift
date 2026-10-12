//
//  OhmSweetOhmApp.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI
import SwiftData

@main
struct OhmSweetOhmApp: App {
    @UIApplicationDelegateAdaptor(OSOAppDelegate.self) private var appDelegate
    @StateObject private var deviceConnectionManager: OSODeviceConnectionManager
    @StateObject private var emotionPresentationController: OSOEmotionPresentationController

    init() {
        OSOAppPreferences.prepareDefaults()

        let deviceConnectionManager = OSODeviceConnectionManager()
        _deviceConnectionManager = StateObject(wrappedValue: deviceConnectionManager)
        _emotionPresentationController = StateObject(
            wrappedValue: OSOEmotionPresentationController(
                onDisplayedEmotionChanged: { [weak deviceConnectionManager] emotion in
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
        }
        .modelContainer(for: OSOTrainingRecord.self)
    }
}
