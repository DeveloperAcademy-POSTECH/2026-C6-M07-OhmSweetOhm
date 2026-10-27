import Foundation

/// Original short vocal performances; WAVs are generated offline, never stretched
/// at playback. Two takes alternate so repeated interaction feels less mechanical.
nonisolated struct OSOEmotionVoiceCue {
    static let variantCount = 2
    let resource: String
    let volume: Float

    /// Lift the intentionally quiet source recordings, retaining 10% peak headroom.
    static func playbackGain(peak: Float) -> Float {
        guard peak.isFinite, peak > 0 else { return 1 }
        return min(2.5, 0.9 / peak)
    }

    init?(_ emotion: OSOEmotion, variant: Int, eating: Bool = false) {
        if eating && emotion == .happy {
            resource = "YampacaSnackEating"
            volume = 1
            return
        }
        // Returning to neutral is silent, rather than another searching cry.
        guard emotion != .idle else { return nil }
        let take = abs(variant % Self.variantCount) + 1
        resource = "YampacaVoice_\(emotion.modelName)_\(take)"
        // Source performances retain their own dynamics; don't attenuate them again.
        volume = 1
    }
}
