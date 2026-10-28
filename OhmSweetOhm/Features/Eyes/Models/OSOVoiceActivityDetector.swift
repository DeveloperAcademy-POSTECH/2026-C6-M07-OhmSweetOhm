import Foundation

/// Local energy-based activity detection, not speech recognition. Hysteresis
/// rejects short clicks and keeps attention through pauses between words.
nonisolated struct OSOVoiceActivityDetector {
    private(set) var isSpeaking = false
    private var noiseFloor: Double = -60
    private var candidateSince: TimeInterval?
    var detectedSpeechStart: TimeInterval? { isSpeaking ? candidateSince : nil }
    var detectedSpeechEnd: TimeInterval? { lastVoiceAt }
    private var lastVoiceAt: TimeInterval?
    private var lastSampleAt: TimeInterval?

    mutating func receive(decibels: Double, at time: TimeInterval) -> Bool? {
        guard decibels.isFinite else { return nil }
        let dt = min(max(time - (lastSampleAt ?? time), 0), 0.1)
        lastSampleAt = time
        let startThreshold = max(-44, noiseFloor + 12)
        let endThreshold = max(-50, noiseFloor + 6)
        if !isSpeaking, decibels < startThreshold {
            noiseFloor += (max(-80, decibels) - noiseFloor) * (1 - exp(-dt / 2))
        }
        if decibels >= (isSpeaking ? endThreshold : startThreshold) {
            lastVoiceAt = time
            if !isSpeaking {
                if candidateSince == nil { candidateSince = time }
                if time - (candidateSince ?? time) >= 0.10 {
                    isSpeaking = true
                    return true
                }
            }
        } else if !isSpeaking {
            candidateSince = nil
        } else if time - (lastVoiceAt ?? time) >= 0.45 {
            isSpeaking = false
            candidateSince = nil
            return false
        }
        return nil
    }
}
