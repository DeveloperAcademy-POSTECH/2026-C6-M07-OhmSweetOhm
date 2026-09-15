import Foundation

/// Replaceable prototype policy. UI never reads these internal weights.
struct AffinityRules {
    var threshold = 5
    var repetitionCooldown: TimeInterval = 20

    func weight(for type: AffinityEventType) -> Int {
        switch type {
        case .petTouched, .petCalled, .userRespondedToPet: return 1
        case .conversationCompleted, .focusSessionCompleted: return 3
        case .specialInteraction: return threshold
        }
    }
}

struct AffinityEngine {
    var rules = AffinityRules()

    /// Returns false only for duplicate delivery. Repeated taps are recorded but rate limited.
    @discardableResult
    func record(_ event: AffinityEvent, in archive: inout AffinityArchive) -> Bool {
        guard !archive.events.contains(where: { $0.id == event.id }) else { return false }
        let previous = archive.events.last(where: { $0.type == event.type })
        archive.events.append(event)
        if let previous, event.timestamp.timeIntervalSince(previous.timestamp) < rules.repetitionCooldown {
            return true
        }
        archive.pendingWeight += rules.weight(for: event.type)
        archive.pendingEventIDs.append(event.id)
        guard archive.pendingWeight >= rules.threshold else { return true }
        let memory = AffinityMemory(
            id: UUID(), createdAt: event.timestamp, eventType: event.type,
            message: event.type.message,
            starPosition: position(at: archive.constellation.stars.count),
            importance: event.type == .specialInteraction ? 1 : 0.5,
            sourceEventIDs: archive.pendingEventIDs
        )
        if let previous = archive.constellation.stars.last {
            archive.constellation.connections.append(StarConnection(from: previous.id, to: memory.id))
        }
        archive.constellation.stars.append(memory)
        archive.pendingWeight = 0
        archive.pendingEventIDs = []
        return true
    }

    /// Ten well-separated slots per sky page; adding pages never moves old stars.
    func position(at index: Int) -> StarPosition {
        let slots: [(Double, Double)] = [
            (0.22, 0.15), (0.54, 0.10), (0.79, 0.23), (0.43, 0.30),
            (0.18, 0.43), (0.68, 0.46), (0.83, 0.64), (0.42, 0.61),
            (0.20, 0.80), (0.60, 0.86)
        ]
        let slot = slots[index % slots.count]
        return StarPosition(page: index / slots.count, x: slot.0, y: slot.1)
    }
}
