// InterfaceOrientationCoordinator.swift
// 앱에서 허용하는 화면 방향을 UIKit에 알려줍니다.
// iPhone은 가로 방향을 사용하고, iPad는 회전과 Split View를 위해 모든 방향을 허용합니다.
// 화면 방향 요청은 현재 활성화된 창에만 보냅니다.

import UIKit
import OSLog

@MainActor
final class InterfaceOrientationCoordinator {
    static let shared = InterfaceOrientationCoordinator()
    // Keep iPad rotation available for Split View; iPhone starts in landscape.
    private(set) var supportedOrientations = InterfaceOrientationCoordinator.allowedOrientations

    private static var allowedOrientations: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return .all
        }
        return .landscape
    }

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "OhmSweetOhm",
        category: "InterfaceOrientation"
    )

    private init() {}

    func enableRotation() {
        updateSupportedOrientations(Self.allowedOrientations)
    }

    private func updateSupportedOrientations(_ orientations: UIInterfaceOrientationMask) {
        supportedOrientations = orientations
        var activeWindowScene: UIWindowScene?
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                if windowScene.activationState == .foregroundActive {
                    activeWindowScene = windowScene
                    break
                }
            }
        }
        guard let windowScene = activeWindowScene else { return }

        for window in windowScene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        windowScene.requestGeometryUpdate(
            .iOS(interfaceOrientations: supportedOrientations)
        ) { [logger] error in
            logger.error("Interface orientation request failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        InterfaceOrientationCoordinator.shared.supportedOrientations
    }
}
