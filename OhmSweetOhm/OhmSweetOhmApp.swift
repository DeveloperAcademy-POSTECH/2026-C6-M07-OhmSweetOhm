//
//  OhmSweetOhmApp.swift
//  OhmSweetOhm
//
//  Created by Bino Kim on 9/25/26.
//

import SwiftUI

@main
struct OhmSweetOhmApp: App {
    init() {
        OSOAppPreferences.prepareDefaults()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
