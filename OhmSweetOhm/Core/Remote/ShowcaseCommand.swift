import Foundation

/// Remote button identifiers are UI names, never new firmware numbers.
nonisolated enum ShowcaseButton: String, CaseIterable, Codable, Sendable {
    case idle, greeting, expectation, happy, questioned, surprised
    case disappointed, angry, dizzy, offerHand, nod, dance, walk, takePhoto
    case carrot, eatingSound, pairingTest, cancel

    var title: String {
        switch self {
        case .pairingTest: "페어링 테스트"
        case .cancel: "즉시 취소"
        case .takePhoto: "사진 찍기"
        case .carrot: "눈 당근 표정"
        case .eatingSound: "당근 먹기"
        case .idle: "기본"
        case .greeting: "인사"
        case .expectation: "기대"
        case .happy: "기쁨"
        case .questioned: "궁금"
        case .surprised: "놀람"
        case .disappointed: "실망"
        case .angry: "화남"
        case .dizzy: "어지러움"
        case .offerHand: "손 주기"
        case .nod: "끄덕임"
        case .dance: "춤추기"
        case .walk: "걷기"
        }
    }

    var expression: CharacterExpressionRequest? {
        switch self {
        case .takePhoto, .carrot, .eatingSound, .pairingTest, .cancel: nil
        case .idle: .emotion(.idle)
        case .greeting: .emotion(.greeting)
        case .expectation: .emotion(.expectation)
        case .happy: .emotion(.happy)
        case .dance: .action(.dance)
        case .walk: .action(.walk)
        case .questioned: .emotion(.questioned)
        case .surprised: .emotion(.surprised)
        case .disappointed: .emotion(.disappointed)
        case .angry: .emotion(.angry)
        case .dizzy: .action(.dizzy)
        case .offerHand: .action(.offerHand)
        case .nod: .action(.nod)
        }
    }
}

nonisolated struct ShowcaseCommand: Codable, Sendable {
    let version: Int
    let id: UUID
    let createdAt: Date
    let button: ShowcaseButton

    init(button: ShowcaseButton, id: UUID = UUID(), createdAt: Date = .now, version: Int = 1) {
        self.version = version
        self.id = id
        self.createdAt = createdAt
        self.button = button
    }
}

/// Queries and explicit mode settings share the same fresh-message gate as buttons.
nonisolated struct InteractionModeCommand: Codable, Sendable {
    let kind: String
    let version: Int
    let id: UUID
    let createdAt: Date
    let enabled: Bool?

    init(enabled: Bool? = nil, id: UUID = UUID(), createdAt: Date = .now, version: Int = 1) {
        self.kind = "interactionMode"
        self.version = version
        self.id = id
        self.createdAt = createdAt
        self.enabled = enabled
    }
}

nonisolated struct ShowcaseReply: Codable, Sendable {
    let id: UUID?
    let accepted: Bool
    let message: String
    var interactionModeEnabled: Bool? = nil
    var isExecuting: Bool? = nil
    var activeCommandID: UUID? = nil
    var activeButton: ShowcaseButton? = nil
}

/// Reject delayed/replayed taps without ever queueing them for reconnection.
nonisolated struct ShowcaseCommandGate {
    private var seen: [UUID: Date] = [:]

    mutating func accept(_ command: ShowcaseCommand, now: Date = .now) -> Bool {
        accept(id: command.id, createdAt: command.createdAt, version: command.version, now: now)
    }

    mutating func accept(_ command: InteractionModeCommand, now: Date = .now) -> Bool {
        guard command.kind == "interactionMode" else { return false }
        return accept(id: command.id, createdAt: command.createdAt, version: command.version, now: now)
    }

    private mutating func accept(id: UUID, createdAt: Date, version: Int, now: Date) -> Bool {
        seen = seen.filter { now.timeIntervalSince($0.value) < 30 }
        let age = now.timeIntervalSince(createdAt)
        guard version == 1, age.isFinite, (-2...5).contains(age),
              seen[id] == nil else { return false }
        if seen.count >= 64, let oldest = seen.min(by: { $0.value < $1.value })?.key {
            seen.removeValue(forKey: oldest)
        }
        seen[id] = now
        return true
    }
}
