import Foundation

enum AffinityEventType: String, Codable, CaseIterable {
    case petTouched, petCalled, conversationCompleted, focusSessionCompleted
    case userRespondedToPet, specialInteraction

    var title: String {
        switch self {
        case .petTouched: return "쓰다듬기"
        case .petCalled: return "불러주기"
        case .conversationCompleted: return "대화"
        case .focusSessionCompleted: return "함께 집중하기"
        case .userRespondedToPet: return "다가온 Pet에게 응답하기"
        case .specialInteraction: return "특별한 경험"
        }
    }

    var message: String {
        switch self {
        case .petTouched: return "네 손길이 포근하게 남았어요."
        case .petCalled: return "오늘은 네가 먼저 나를 불러줬어요."
        case .conversationCompleted: return "오늘은 함께 이야기를 나눴어요."
        case .focusSessionCompleted: return "한동안 같이 집중했어요."
        case .userRespondedToPet: return "내가 먼저 다가갔는데 네가 반응해줬어요."
        case .specialInteraction: return "함께한 특별한 순간을 기억해요."
        }
    }
}

struct AffinityEvent: Identifiable, Codable, Equatable {
    var id = UUID()
    let type: AffinityEventType
    var timestamp = Date()
    var metadata: [String: String] = [:]
}

struct StarPosition: Codable, Equatable {
    let page: Int
    let x: Double
    let y: Double
}

struct AffinityMemory: Identifiable, Codable, Equatable {
    let id: UUID
    let createdAt: Date
    let eventType: AffinityEventType
    let message: String
    let starPosition: StarPosition
    let importance: Double
    let sourceEventIDs: [UUID]
}

struct StarConnection: Codable, Equatable, Identifiable {
    let from: UUID
    let to: UUID
    var id: UUID { to }
}

struct ConstellationState: Codable, Equatable {
    var stars: [AffinityMemory] = []
    var connections: [StarConnection] = []
}

struct AffinityArchive: Codable, Equatable {
    var version = 1
    var events: [AffinityEvent] = []
    var pendingEventIDs: [UUID] = []
    var pendingWeight = 0
    var constellation = ConstellationState()
}
