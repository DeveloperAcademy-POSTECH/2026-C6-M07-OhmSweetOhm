// InterfaceOrientationCoordinator.swift
// 앱에서 허용하는 화면 방향을 UIKit에 알려줍니다.
// 스플래시와 이름 짓기는 세로로 표시하고, 이후 기기 회전에 따라 모드를 전환합니다.
// 화면 방향 요청은 현재 활성화된 창에만 보냅니다.

import UIKit
import OSLog

@MainActor
final class InterfaceOrientationCoordinator {
    static let shared = InterfaceOrientationCoordinator()
    // Start in portrait before the splash view's first layout.
    private(set) var supportedOrientations: UIInterfaceOrientationMask = .portrait

    private static var allowedOrientations: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return .all
        }
        return .allButUpsideDown
    }

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "OhmSweetOhm",
        category: "InterfaceOrientation"
    )

    private init() {}

    func enableRotation(preferredOrientation: UIInterfaceOrientationMask? = nil) {
        updateSupportedOrientations(Self.allowedOrientations, requestedOrientation: preferredOrientation)
    }

    func lockPortrait() {
        updateSupportedOrientations(.portrait)
    }

    private func updateSupportedOrientations(
        _ orientations: UIInterfaceOrientationMask,
        requestedOrientation: UIInterfaceOrientationMask? = nil
    ) {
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
            .iOS(interfaceOrientations: requestedOrientation ?? supportedOrientations)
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
