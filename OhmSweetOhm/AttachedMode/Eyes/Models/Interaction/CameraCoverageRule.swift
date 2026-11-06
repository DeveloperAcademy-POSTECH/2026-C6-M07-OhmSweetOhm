import Foundation

/// Confirm coverage briefly and require uncovering before another reaction.
nonisolated struct CameraCoverageRule {
    private var coveredSince: TimeInterval?
    private var uncoveredSince: TimeInterval?
    private var reacted = false

    mutating func receive(coveredFraction: Double, at time: TimeInterval) -> Bool {
        guard coveredFraction.isFinite else { coveredSince = nil; return false }
        if coveredFraction >= 0.90 {
            uncoveredSince = nil
            if coveredSince == nil { coveredSince = time }
            guard !reacted, time - (coveredSince ?? time) >= 0.4 else { return false }
            reacted = true
            return true
        }
        coveredSince = nil
        if coveredFraction < 0.75 {
            if uncoveredSince == nil { uncoveredSince = time }
            if time - (uncoveredSince ?? time) >= 0.5 { reacted = false }
        } else {
            uncoveredSince = nil
        }
        return false
    }
}
