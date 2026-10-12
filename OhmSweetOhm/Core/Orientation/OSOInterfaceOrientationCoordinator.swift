import UIKit
import OSLog

@MainActor
final class OSOInterfaceOrientationCoordinator {
    static let shared = OSOInterfaceOrientationCoordinator()

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "OhmSweetOhm",
        category: "InterfaceOrientation"
    )
    private(set) var supportedOrientations: UIInterfaceOrientationMask = .portrait

    private init() {}

    func enterEyeLandscape() {
        request(.landscapeRight)
    }

    func restoreAppPortrait() {
        request(.portrait)
    }

    private func request(_ orientations: UIInterfaceOrientationMask) {
        supportedOrientations = orientations

        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else {
            return
        }

        let preferences = UIWindowScene.GeometryPreferences.iOS(
            interfaceOrientations: orientations
        )
        windowScene.requestGeometryUpdate(preferences) { [logger] error in
            logger.error("Interface orientation request failed: \(error.localizedDescription, privacy: .public)")
        }
        windowScene.windows.forEach {
            $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

final class OSOAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OSOInterfaceOrientationCoordinator.shared.supportedOrientations
    }
}
