import SwiftUI
import UIKit
import UserNotifications

extension Notification.Name {
    static let openWalkFeature = Notification.Name("openWalkFeature")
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
