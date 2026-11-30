import Foundation

nonisolated enum EyeDisplayMode: Equatable {
    case normal
    case sensorTriggered
    case watchControl
    case interaction
    case manualPreview

    var showsEyes: Bool { self != .normal }
}

extension EyeDisplayMode {
    /// A watch mode choice replaces every attached entry path, including sensor and tutorial entry.
    func watchDestination(interactionEnabled: Bool) -> EyeDisplayMode? {
        guard showsEyes else { return nil }
        return interactionEnabled ? .interaction : .watchControl
    }
}
