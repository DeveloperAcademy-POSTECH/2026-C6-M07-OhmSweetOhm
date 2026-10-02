//
//  ContentView.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var deviceConnectionManager: OSODeviceConnectionManager

    var body: some View {
        NavigationStack {
            OSOHomeView()
        }
        .overlay(alignment: .topLeading) {
            OSODeviceConnectionStatusView()
                .padding(.top, 8)
                .padding(.leading, 12)
        }
        .task {
            deviceConnectionManager.start()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(OSODeviceConnectionManager())
}
