import Foundation

@MainActor enum OSOHardwareSnackReaction {
    @discardableResult
    static func receive(_ signal: OSOCarrotSignal, attached: Bool, active: Bool,
                        connected: Bool, store: OSOAlpacaStateStore) -> Bool {
        guard attached, active, connected else { return false }
        // Existing careReactionID -> happy eyes -> SET_EMOTION(2) for ears/arms.
        // A carrot is a treat: it does not consume hay or change farm nutrition.
        return store.send(.carrotProvided, id: signal.id)
    }
}
