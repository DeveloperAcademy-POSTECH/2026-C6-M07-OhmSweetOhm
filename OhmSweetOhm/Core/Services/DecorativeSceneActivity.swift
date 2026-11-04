import SwiftUI

private struct DecorativeScenesPausedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var decorativeScenesPaused: Bool {
        get { self[DecorativeScenesPausedKey.self] }
        set { self[DecorativeScenesPausedKey.self] = newValue }
    }
}
