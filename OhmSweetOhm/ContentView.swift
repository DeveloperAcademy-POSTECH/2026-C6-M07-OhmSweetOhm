//
//  ContentView.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(OSOAppPreferences.hasCompletedNamingKey) private var hasCompletedNaming = false

    var body: some View {
        Group {
            if hasCompletedNaming {
                NavigationStack {
                    OSOHomeView()
                }
            } else {
                OSONameOnboardingView()
            }
        }
        .task(id: scenePhase) {
            if scenePhase == .active { OSOTestEventStore.shared.record("app_active") }
            if scenePhase == .background { OSOTestEventStore.shared.record("app_background") }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(OSODeviceConnectionManager())
}
