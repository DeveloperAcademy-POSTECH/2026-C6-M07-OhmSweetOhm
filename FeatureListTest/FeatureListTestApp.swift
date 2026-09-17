import SwiftUI
import UIKit
import UserNotifications

extension Notification.Name {
    static let openWalkFeature = Notification.Name("openWalkFeature")
    static let walkReactionRequested = Notification.Name("walkReactionRequested")
}

enum WalkExternalActionStore {
    private static let key = "walk.pending-external-reaction"

    static func save(_ source: WalkReactionSource) {
        UserDefaults.standard.set(source.rawValue, forKey: key)
    }

    static func consume() -> WalkReactionSource? {
        guard let rawValue = UserDefaults.standard.string(forKey: key),
              let source = WalkReactionSource(rawValue: rawValue) else { return nil }
        UserDefaults.standard.removeObject(forKey: key)
        return source
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        []
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.content.userInfo["destination"] as? String == "walk" else {
            return
        }

        await MainActor.run {
            WalkExternalActionStore.save(.notification)
            NotificationCenter.default.post(name: .openWalkFeature, object: nil)
        }
    }
}

@main
struct FeatureListTestApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var affinityStore = AffinityStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(affinityStore)
        }
    }
}
