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
    @StateObject private var deviceConnectionManager = OSODeviceConnectionManager()

    init() {
        OSOAppPreferences.prepareDefaults()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(deviceConnectionManager)
        }
        .modelContainer(for: OSOTrainingRecord.self)
    }
}
