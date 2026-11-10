import Foundation

/// One photo per visit, only while the eyes and camera are ready in the entry window.
nonisolated struct AttachedMemoryPhotoSchedule {
    let startedAt: TimeInterval
    let delay: TimeInterval
    private(set) var hasRequested = false

    init(startedAt: TimeInterval = ProcessInfo.processInfo.systemUptime,
         delay: TimeInterval = Double.random(in: 5...10)) {
        self.startedAt = startedAt
        self.delay = delay.isFinite ? min(10, max(5, delay)) : 5
    }

    func hasExpired(at now: TimeInterval) -> Bool { now - startedAt > 10 }

    mutating func requestIfReady(at now: TimeInterval, eyesOpen: Bool, cameraReady: Bool) -> Bool {
        guard !hasRequested, now.isFinite, now - startedAt >= delay,
              !hasExpired(at: now), eyesOpen, cameraReady else { return false }
        hasRequested = true
        return true
    }
}
