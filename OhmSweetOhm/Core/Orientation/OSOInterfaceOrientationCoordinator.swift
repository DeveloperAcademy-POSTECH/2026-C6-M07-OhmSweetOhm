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

    func enableHomeRotation() {
        let preferredOrientation: UIInterfaceOrientationMask
        switch UIDevice.current.orientation {
        case .portrait: preferredOrientation = .portrait
        case .landscapeLeft: preferredOrientation = .landscapeRight
        case .landscapeRight: preferredOrientation = .landscapeLeft
        default: preferredOrientation = .allButUpsideDown
        }
        request(.allButUpsideDown, preferredOrientation: preferredOrientation)
    }

    func restoreAppPortrait() {
        request(.portrait)
    }

    private func request(
        _ orientations: UIInterfaceOrientationMask,
        preferredOrientation: UIInterfaceOrientationMask? = nil
    ) {
        supportedOrientations = orientations

        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else {
            return
        }

        windowScene.windows.forEach {
            $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        let preferences = UIWindowScene.GeometryPreferences.iOS(
            interfaceOrientations: preferredOrientation ?? orientations
        )
        windowScene.requestGeometryUpdate(preferences) { [logger] error in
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
