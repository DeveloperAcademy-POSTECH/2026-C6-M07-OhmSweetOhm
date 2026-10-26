import Combine
import Foundation

@MainActor
final class OSOInteractionService: ObservableObject {
    private let store: OSOAlpacaStateStore
    private var speechActive = false
    private var pettingActive = false
    private var lastSample: TimeInterval?
    private var segmentStartedAt = Date.now
    private var accumulated = OSOInteractionData()
    private var pending: [OSOInteractionEvent] = []
    private var timer: Task<Void, Never>?
    private let uptime: () -> TimeInterval
    private let date: () -> Date

    init(
        store: OSOAlpacaStateStore,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        date: @escaping () -> Date = { .now }
    ) {
        self.store = store
        self.uptime = uptime
        self.date = date
        segmentStartedAt = date()
    }

    func setSpeechActive(_ active: Bool) {
        sample()
        speechActive = active
        updateTimer()
        if !active { flush() }
    }

    func setPettingActive(_ active: Bool) {
        sample()
        pettingActive = active
        updateTimer()
        if !active { flush() }
    }

    func stop() {
        sample()
        speechActive = false
        pettingActive = false
        timer?.cancel()
        timer = nil
        flush()
        lastSample = nil
    }

    private func sample() {
        let now = uptime()
        if let previous = lastSample {
            let delta = max(0, now - previous)
            if speechActive { accumulated.speechDuration += delta }
            if pettingActive { accumulated.pettingDuration += delta }
        }
        lastSample = now
    }

    func flush() {
        sample()
        let now = date()
        if accumulated.duration > 0 {
            // Measurement uses uptime even if the device wall clock changes.
            let end = max(
                now, segmentStartedAt.addingTimeInterval(max(accumulated.speechDuration, accumulated.pettingDuration)))
            pending.append(
                OSOInteractionEvent(
                    id: UUID(), startedAt: segmentStartedAt,
                    endedAt: end, data: accumulated))
            accumulated = OSOInteractionData()
        }
        segmentStartedAt = now
        while let event = pending.first {
            guard store.send(.interactionRecorded(event), id: event.id) else { break }
            pending.removeFirst()
        }
    }

    private func updateTimer() {
        guard speechActive || pettingActive else {
            timer?.cancel()
            timer = nil
            return
        }
        guard timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(OSOCareRules.interactionCommitInterval)) } catch { return }
                self?.flush()
            }
        }
    }
}
