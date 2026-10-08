//
//  ContentView.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            OSOHomeView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(OSODeviceConnectionManager())
}
