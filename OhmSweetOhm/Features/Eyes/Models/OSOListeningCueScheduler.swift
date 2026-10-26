import Foundation

/// Opportunities expire rather than waiting in a periodic animation queue.
nonisolated struct OSOListeningCueScheduler {
    private var text = ""
    private var textVersion: UInt64 = 0
    private var lastCuedVersion: UInt64 = 0
    private var opportunity: (due: TimeInterval, expires: TimeInterval)?
    private var lastCueAt: TimeInterval = -.infinity

    mutating func observeSpeech(_ active: Bool, at time: TimeInterval) {
        if active {
            opportunity = nil
        } else {
            if textVersion > lastCuedVersion { offer(at: time + 0.12) }
        }
    }

    mutating func observeTranscript(_ value: String, isFinal: Bool, at time: TimeInterval) {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != text else { return }
        text = value
        textVersion &+= 1
        // A boundary cue conveys receipt, never agreement with unfinished content.
        let boundary = ["어", "요", "다", "고", "는데", "지만", "서", ".", ",", "?", "!"].contains { value.hasSuffix($0) }
        opportunity = nil
        if isFinal || boundary { offer(at: time + 0.2) }
    }

    mutating func invalidateTranscript() { opportunity = nil }

    mutating func takeOpportunity(at time: TimeInterval) -> Bool {
        guard let opportunity, time >= opportunity.due else { return false }
        self.opportunity = nil
        guard time <= opportunity.expires, time - lastCueAt >= 3,
              textVersion > lastCuedVersion else { return false }
        return true
    }

    mutating func didPerform(at time: TimeInterval) {
        lastCueAt = time
        lastCuedVersion = textVersion
    }

    private mutating func offer(at time: TimeInterval) {
        opportunity = (time, time + 0.8)
    }
}
