import Foundation

enum OSOEmotion: UInt8, CaseIterable, Sendable {
    case idle = 0
    case greeting = 1
    case happy = 2
    case surprised = 3
    case questioned = 4
    case disappointed = 5
    case angry = 6
    case expectation = 7
    case dizzy = 8
    case closedDownFast = 9
    case closedDownSlow = 10
    case closedUp = 11

    nonisolated static var displayOrder: [Self] {
        [.idle, .greeting, .expectation, .happy, .questioned, .surprised,
         .disappointed, .angry, .dizzy, .closedDownFast, .closedDownSlow, .closedUp]
    }

    nonisolated var isClosedExpression: Bool {
        self == .closedDownFast || self == .closedDownSlow || self == .closedUp
    }

    /// Firmware v1 understands only 0...6. Additional expressions are eye-only.
    nonisolated var firmwareCode: UInt8? { rawValue <= 6 ? rawValue : nil }

    nonisolated var modelName: String {
        switch self {
        case .closedDownFast: "closed-down-fast"
        case .closedDownSlow: "closed-down-slow"
        case .closedUp: "closed-up"
        default: String(describing: self)
        }
    }
}


/// Production response budget. Revision checks still reject superseded input
/// immediately; a slower answer is eligible only while its situation is current.
nonisolated enum OSOEmotionTiming {
    static let decisionLifetime: TimeInterval = 8
    static let networkTimeout: TimeInterval = 8
    static let minimumRequestInterval: TimeInterval = 1.5
    static let listeningRequestInterval: TimeInterval = 0.6
    static let listeningStability: TimeInterval = 0.12
}
