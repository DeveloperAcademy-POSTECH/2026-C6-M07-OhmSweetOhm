import Foundation

/// Original short vocal performances; WAVs are generated offline, never stretched
/// at playback. Two takes alternate so repeated interaction feels less mechanical.
nonisolated struct OSOEmotionVoiceCue {
    static let variantCount = 2
    let resource: String
    let volume: Float

    init?(_ emotion: OSOEmotion, variant: Int, intensity: Float = 1) {
        // Returning to neutral is silent, rather than another searching cry.
        guard emotion != .idle else { return nil }
        let take = abs(variant % Self.variantCount) + 1
        resource = "YampacaVoice_\(emotion.modelName)_\(take)"
        let base: Float
        switch emotion {
        case .angry, .surprised: base = 0.56
        case .disappointed, .closedDownFast, .closedDownSlow, .closedUp: base = 0.48
        default: base = 0.62
        }
        volume = base * 1.5 * min(max(intensity, 0), 1)
    }
}

/// Visual reactions remain available when a repeated vocalization is suppressed.
nonisolated struct OSOVocalizationPolicy {
    private var lastPlayedAt: TimeInterval?
    private var lastEmotionAt: [OSOEmotion: TimeInterval] = [:]
    private var nextTake: [OSOEmotion: Int] = [:]

    func cue(for emotion: OSOEmotion, at time: TimeInterval, speechIsActive: Bool) -> OSOEmotionVoiceCue? {
        guard time.isFinite, !speechIsActive, emotion != .idle else { return nil }
        if let lastPlayedAt, time - lastPlayedAt < 1.5 { return nil }
        if let last = lastEmotionAt[emotion], time - last < 8 { return nil }
        let repeated = lastEmotionAt[emotion].map { time - $0 < 25 } ?? false
        return OSOEmotionVoiceCue(emotion, variant: nextTake[emotion, default: 0],
                                  intensity: repeated ? 0.72 : 1)
    }

    mutating func didPlay(_ emotion: OSOEmotion, at time: TimeInterval) {
        lastPlayedAt = time
        lastEmotionAt[emotion] = time
        nextTake[emotion] = (nextTake[emotion, default: 0] + 1) % OSOEmotionVoiceCue.variantCount
    }
}

/// Digital reference levels are not acoustic dBA. Physical SPL needs calibration.
nonisolated enum OSOVoiceLevel {
    static let targetDBA = 62.5
    static let referenceDistanceCM = 50
    // 0.1 reduced the earlier amplified cues by 8.6...12.4 dB.
    // Restore audible headroom; the per-buffer peak ceiling remains authoritative.
    static let referenceRMS = 0.4
    static let peakLimit = 0.9
    static let outputBoostDB = 20.0

    static func requestedGain(rms: Double, correctionDB: Double, boostDB: Double = outputBoostDB) -> Double {
        guard rms.isFinite, correctionDB.isFinite, boostDB.isFinite, rms > 0 else { return 0 }
        let correction = min(max(correctionDB, -24), 24)
        return referenceRMS / rms * pow(10, (correction + boostDB) / 20)
    }

    static func gain(rms: Double, peak: Double, correctionDB: Double, boostDB: Double = outputBoostDB) -> Double {
        guard peak.isFinite, peak > 0 else { return 0 }
        return min(requestedGain(rms: rms, correctionDB: correctionDB, boostDB: boostDB), peakLimit / peak)
    }

    static func correctedDB(current: Double, measuredDBA: Double) -> Double {
        min(max(current + targetDBA - measuredDBA, -24), 24)
    }
}
