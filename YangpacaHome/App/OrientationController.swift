import SwiftUI
import UIKit
import Combine

@MainActor
final class OrientationController: ObservableObject {
    static let shared = OrientationController()
    @Published private(set) var landscape = false
    @Published var errorMessage: String?
    var mask: UIInterfaceOrientationMask { landscape ? .landscapeRight : .portrait }

    func setLandscape(_ enabled: Bool) {
        let previous = landscape
        landscape = enabled
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else {
            landscape = previous
            errorMessage = "화면을 전환하지 못했어요. 잠시 후 다시 시도해 주세요."
            return
        }
        var controller = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        while let current = controller {
            current.setNeedsUpdateOfSupportedInterfaceOrientations()
            controller = current.presentedViewController
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { [weak self] _ in
            Task { @MainActor in
                self?.landscape = previous
                self?.errorMessage = "화면을 전환하지 못했어요. 잠시 후 다시 시도해 주세요."
            }
        }
    }
}

@MainActor
final class YangpacaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationController.shared.mask
    }
}
