// InterfaceOrientationCoordinator.swift
// 앱에서 허용하는 화면 방향을 UIKit에 알려줍니다.
// 스플래시와 이름 짓기는 세로로 표시하고, 이후 모드 전환 요청에 맞춰 방향을 변경합니다.
// 화면 방향 요청은 현재 활성화된 창에만 보냅니다.

import UIKit
import OSLog

@MainActor
final class InterfaceOrientationCoordinator {
    static let shared = InterfaceOrientationCoordinator()

    private enum OrientationRequestError: LocalizedError {
        case noActiveWindowScene

        var errorDescription: String? {
            "활성화된 앱 화면을 찾지 못했습니다."
        }
    }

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

    func enableRotation(
        preferredOrientation: UIInterfaceOrientationMask? = nil,
        onFailure: (@MainActor (Error) -> Void)? = nil
    ) {
        updateSupportedOrientations(
            Self.allowedOrientations,
            requestedOrientation: preferredOrientation,
            onFailure: onFailure
        )
    }

    func lockLandscape(
        preferredOrientation: UIInterfaceOrientationMask = .landscapeRight,
        onFailure: (@MainActor (Error) -> Void)? = nil
    ) {
        updateSupportedOrientations(
            .landscape,
            requestedOrientation: preferredOrientation,
            onFailure: onFailure
        )
    }

    func lockPortrait(onFailure: (@MainActor (Error) -> Void)? = nil) {
        updateSupportedOrientations(.portrait, onFailure: onFailure)
    }

    private func updateSupportedOrientations(
        _ orientations: UIInterfaceOrientationMask,
        requestedOrientation: UIInterfaceOrientationMask? = nil,
        onFailure: (@MainActor (Error) -> Void)? = nil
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
        guard let windowScene = activeWindowScene else {
            onFailure?(OrientationRequestError.noActiveWindowScene)
            return
        }

        for window in windowScene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        windowScene.requestGeometryUpdate(
            .iOS(interfaceOrientations: requestedOrientation ?? supportedOrientations)
        ) { [logger] error in
            logger.error("Interface orientation request failed: \(error.localizedDescription, privacy: .public)")
            guard let onFailure else { return }
            Task { @MainActor in onFailure(error) }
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
