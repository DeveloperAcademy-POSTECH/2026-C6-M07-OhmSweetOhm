//
//  ContentView.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

struct ContentView: View {
    @AppStorage(OSOAppPreferences.hasCompletedNamingKey) private var hasCompletedNaming = false

    var body: some View {
        if hasCompletedNaming {
            NavigationStack {
                OSOHomeView()
            }
        } else {
            OSONameOnboardingView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(OSODeviceConnectionManager())
}
