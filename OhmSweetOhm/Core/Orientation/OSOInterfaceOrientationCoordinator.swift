import UIKit
import OSLog

@MainActor
final class OSOInterfaceOrientationCoordinator {
    static let shared = OSOInterfaceOrientationCoordinator()
    let supportedOrientations: UIInterfaceOrientationMask = .allButUpsideDown

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "OhmSweetOhm",
        category: "InterfaceOrientation"
    )

    private init() {}

    func enableRotation() {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else { return }

        windowScene.windows.forEach {
            $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        windowScene.requestGeometryUpdate(
            .iOS(interfaceOrientations: supportedOrientations)
        ) { [logger] error in
            logger.error("Interface orientation request failed: \(error.localizedDescription, privacy: .public)")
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
