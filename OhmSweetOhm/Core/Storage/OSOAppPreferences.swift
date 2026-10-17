import Foundation

enum OSOAppPreferences {
    static let yampacaNameKey = "yampaca.name.v1"
    static let homeGuidebookSeenKey = "guidebook.home-seen.v1"
    static let galleryGuidebookSeenKey = "guidebook.gallery-seen.v1"
    static let arGuidebookSeenKey = "guidebook.ar-seen.v1"
    static let hasCompletedNamingKey = "onboarding.naming-completed.v1"
    static let notificationsEnabledKey = "notifications.enabled.v1"
    static let firstLaunchTimestampKey = "app.first-launch-timestamp.v1"

    static func prepareDefaults(userDefaults: UserDefaults = .standard) {
        userDefaults.register(defaults: [
            yampacaNameKey: "양파카",
            notificationsEnabledKey: true
        ])

        guard userDefaults.object(forKey: firstLaunchTimestampKey) == nil else {
            return
        }

        userDefaults.set(
            Date().timeIntervalSince1970,
            forKey: firstLaunchTimestampKey
        )
    }
}
