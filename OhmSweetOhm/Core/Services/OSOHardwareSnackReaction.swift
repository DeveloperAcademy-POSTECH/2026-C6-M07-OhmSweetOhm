import Foundation

@MainActor enum OSOHardwareSnackReaction {
    @discardableResult
    static func receive(_ signal: OSOCarrotSignal, attached: Bool, active: Bool,
                        connected: Bool, store: OSOAlpacaStateStore) -> Bool {
        guard attached, active, connected else { return false }
        // ESP32 already runs the happy body motion. iPhone only shows happy eyes and eating audio.
        // A carrot is a treat: it does not consume hay or change farm nutrition.
        return store.send(.carrotProvided, id: signal.id)
    }
}
