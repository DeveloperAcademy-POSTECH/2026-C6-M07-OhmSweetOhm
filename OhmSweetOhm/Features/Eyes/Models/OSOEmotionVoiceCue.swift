import Foundation

/// Original short vocal performances; WAVs are generated offline, never stretched
/// at playback. Two takes alternate so repeated interaction feels less mechanical.
nonisolated struct OSOEmotionVoiceCue {
    static let variantCount = 2
    let resource: String
    let volume: Float

    init?(_ emotion: OSOEmotion, variant: Int, eating: Bool = false) {
        if eating && emotion == .happy {
            resource = "YampacaSnackEating"
            volume = 0.62
            return
        }
        // Returning to neutral is silent, rather than another searching cry.
        guard emotion != .idle else { return nil }
        let take = abs(variant % Self.variantCount) + 1
        resource = "YampacaVoice_\(emotion.modelName)_\(take)"
        switch emotion {
        case .angry, .surprised: volume = 0.56
        case .disappointed, .closedDownFast, .closedDownSlow, .closedUp: volume = 0.48
        default: volume = 0.62
        }
    }
}
