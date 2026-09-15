import SwiftUI

@main
struct FeatureListTestApp: App {
    @StateObject private var affinityStore = AffinityStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(affinityStore)
        }
    }
}
