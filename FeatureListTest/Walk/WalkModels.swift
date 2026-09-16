import Foundation

enum WalkPhase: String, CaseIterable, Codable {
    case idle
    case walking
    case discovered
    case viewingTogether
    case ending
    case finished

    var title: String {
        switch self {
        case .idle: "시작 전"
        case .walking: "산책 중"
        case .discovered: "발견"
        case .viewingTogether: "같이 보는 중"
        case .ending: "종료 확인"
        case .finished: "산책 완료"
        }
    }
}

enum YangpacaBehavior: String, CaseIterable, Identifiable, Codable {
    case following
    case goingAhead
    case lookingBack
    case waiting
    case wandering
    case circling
    case returning
    case discovering
    case suggesting
    case reacting

    var id: Self { self }

    var title: String {
        switch self {
        case .following: "따라오기"
        case .goingAhead: "앞서가기"
        case .lookingBack: "뒤돌아보기"
        case .waiting: "기다리기"
        case .wandering: "주변 탐색하기"
        case .circling: "주변 맴돌기"
        case .returning: "돌아오기"
        case .discovering: "무언가 발견하기"
        case .suggesting: "먼저 제안하기"
        case .reacting: "반응하기"
        }
    }

    var message: String {
        switch self {
        case .following: "양파카가 곁에서 함께 걷고 있어요."
        case .goingAhead: "양파카가 신나서 조금 앞서가요."
        case .lookingBack: "양파카가 잘 따라오는지 뒤돌아봐요."
        case .waiting: "양파카가 멈춰서 기다리고 있어요."
        case .wandering: "양파카가 사용자 주변을 자유롭게 탐색해요."
        case .circling: "양파카가 사용자 주위를 천천히 맴돌아요."
        case .returning: "멀리 갔던 양파카가 다시 곁으로 돌아와요."
        case .discovering: "양파카가 흥미로운 것을 발견했어요."
        case .suggesting: "양파카가 이쪽으로 가보자고 제안해요."
        case .reacting: "양파카가 교감에 기쁘게 반응해요."
        }
    }
}

enum IntimacyLevel: Int, CaseIterable, Identifiable {
    case level1 = 1
    case level2
    case level3
    case level4

    var id: Int { rawValue }
    var title: String { "Lv.\(rawValue)" }

    var availableBehaviors: [YangpacaBehavior] {
        switch self {
        case .level1:
            [.following]
        case .level2:
            [.following, .goingAhead, .lookingBack, .wandering]
        case .level3:
            [.following, .goingAhead, .lookingBack, .wandering, .circling, .returning, .discovering]
        case .level4:
            [
                .following,
                .goingAhead,
                .lookingBack,
                .wandering,
                .circling,
                .returning,
                .discovering,
                .waiting,
                .suggesting
            ]
        }
    }
}

enum MockMoveDirection {
    case forward
    case backward
    case left
    case right
}

struct WalkSession: Equatable, Codable {
    let startDate: Date
    var endDate: Date?
    var distance: Double

    func elapsedTime(at currentDate: Date = Date()) -> TimeInterval {
        max(0, (endDate ?? currentDate).timeIntervalSince(startDate))
    }
}

enum WalkReactionKind: String, CaseIterable, Identifiable, Codable {
    case goingAhead
    case waiting
    case discovery

    var id: Self { self }

    var title: String {
        switch self {
        case .goingAhead: "먼저 달려가기"
        case .waiting: "멈춰서 기다리기"
        case .discovery: "무언가 발견하기"
        }
    }

    var actionTitle: String {
        switch self {
        case .goingAhead: "양파카 확인"
        case .waiting: "같이 가자"
        case .discovery: "같이 보기"
        }
    }
}

enum WalkReactionSource: String, Codable {
    case inApp
    case liveActivity
    case notification

    var title: String {
        switch self {
        case .inApp: "앱"
        case .liveActivity: "Live Activity"
        case .notification: "알림"
        }
    }
}

struct WalkReactionEvent: Identifiable, Equatable, Codable {
    var id: WalkReactionKind { kind }
    let kind: WalkReactionKind
    let presentedAt: Date
    var respondedAt: Date?
    var responseSource: WalkReactionSource?

    var didRespond: Bool { respondedAt != nil }

    var responseTime: TimeInterval? {
        guard let respondedAt else { return nil }
        return max(0, respondedAt.timeIntervalSince(presentedAt))
    }
}

struct MockDiscovery: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String
    let symbolName: String

    static let sample = MockDiscovery(
        title: "반짝이는 노란 꽃",
        detail: "양파카가 산책길 옆에서 작은 꽃을 먼저 발견했어요.",
        symbolName: "camera.macro"
    )
}
