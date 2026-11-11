import Foundation

nonisolated enum CameraCoverageSensitivity: Sendable {
    case standard, onboarding

    var holdDuration: TimeInterval { self == .onboarding ? 0.1 : 0.4 }
    var entryFraction: Double { self == .onboarding ? 0.72 : 0.90 }
    var sustainedFraction: Double { self == .onboarding ? 0.58 : 0.90 }
    var uncoveredFraction: Double { self == .onboarding ? 0.45 : 0.75 }
    var interruptionGrace: TimeInterval { self == .onboarding ? 0.12 : 0 }
}

/// Confirm coverage, tolerate brief exposure flicker, and require uncovering to rearm.
nonisolated struct CameraCoverageRule {
    private let holdDuration: TimeInterval
    private let sensitivity: CameraCoverageSensitivity
    private var coveredSince: TimeInterval?
    private var interruptedSince: TimeInterval?
    private var uncoveredSince: TimeInterval?
    private var lastSampleAt: TimeInterval?
    private var reacted = false

    init(holdDuration: TimeInterval = 0.4, sensitivity: CameraCoverageSensitivity = .standard) {
        self.holdDuration = holdDuration
        self.sensitivity = sensitivity
    }

    mutating func receive(coveredFraction: Double, at time: TimeInterval) -> Bool {
        guard coveredFraction.isFinite, (0...1).contains(coveredFraction), time.isFinite else {
            coveredSince = nil
            interruptedSince = nil
            uncoveredSince = nil
            lastSampleAt = nil
            return false
        }
        // A capture stall cannot count as sustained coverage or uncovering.
        if let lastSampleAt, time < lastSampleAt || (sensitivity == .onboarding && time - lastSampleAt > 0.3) {
            coveredSince = nil
            interruptedSince = nil
            uncoveredSince = nil
        }
        lastSampleAt = time
        let threshold = coveredSince == nil ? sensitivity.entryFraction : sensitivity.sustainedFraction
        if coveredFraction >= threshold {
            uncoveredSince = nil
            if let interruption = interruptedSince {
                if time - interruption <= sensitivity.interruptionGrace, let start = coveredSince {
                    // Preserve progress, but do not count the uncertain interval as covered time.
                    coveredSince = start + time - interruption
                } else {
                    coveredSince = coveredFraction >= sensitivity.entryFraction ? time : nil
                }
                interruptedSince = nil
            }
            if coveredSince == nil, coveredFraction >= sensitivity.entryFraction { coveredSince = time }
            guard let start = coveredSince, !reacted, time - start >= holdDuration else { return false }
            reacted = true
            return true
        }
        if coveredSince != nil, sensitivity.interruptionGrace > 0 {
            if interruptedSince == nil { interruptedSince = time }
            if time - (interruptedSince ?? time) > sensitivity.interruptionGrace {
                coveredSince = nil
                interruptedSince = nil
            }
        } else {
            coveredSince = nil
        }
        if coveredFraction < sensitivity.uncoveredFraction {
            if uncoveredSince == nil { uncoveredSince = time }
            if time - (uncoveredSince ?? time) >= 0.5 { reacted = false }
        } else {
            uncoveredSince = nil
        }
        return false
    }
}

/// Samples the same small grid for both modes. Onboarding also accepts softly lit,
/// blurred skin rather than requiring an almost black or strongly red lens cover.
/// This remains an image heuristic, not a physical lens-coverage measurement.
nonisolated enum CameraCoverageEstimator {
    static func coveredFraction(bgra: UnsafeBufferPointer<UInt8>, width: Int, height: Int,
                                bytesPerRow: Int, sensitivity: CameraCoverageSensitivity) -> Double {
        guard width > 0, height > 0, bytesPerRow >= width * 4,
              bgra.count >= bytesPerRow * height else { return 0 }
        let forgiving = sensitivity == .onboarding
        var covered = 0
        let grid = 20
        for row in 0..<grid {
            for column in 0..<grid {
                var dark = 0, warm = 0
                var sum = 0.0, squares = 0.0
                for y in 0..<4 {
                    for x in 0..<4 {
                        let px = min(width - 1, (column * 4 + x) * width / (grid * 4))
                        let py = min(height - 1, (row * 4 + y) * height / (grid * 4))
                        let offset = py * bytesPerRow + px * 4
                        let b = Double(bgra[offset]), g = Double(bgra[offset + 1]), r = Double(bgra[offset + 2])
                        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        if luminance <= (forgiving ? 50 : 35) { dark += 1 }
                        if forgiving {
                            if r > 50 && r > g * 1.08 && r > b * 1.18 { warm += 1 }
                        } else if r > 45 && r > g * 1.45 && r > b * 1.45 {
                            warm += 1
                        }
                        sum += luminance
                        squares += luminance * luminance
                    }
                }
                let variance = max(0, squares / 16 - pow(sum / 16, 2))
                let minimum = forgiving ? 12 : 15
                if dark >= minimum || (warm >= minimum && variance <= (forgiving ? 225 : 100)) {
                    covered += 1
                }
            }
        }
        return Double(covered) / Double(grid * grid)
    }
}
