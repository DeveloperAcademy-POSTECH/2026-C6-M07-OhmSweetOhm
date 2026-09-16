import Foundation

enum ButtPatReaction: String, Equatable {
    case surprised
    case happy
    case excited

    var title: String {
        switch self {
        case .surprised: "깜짝이야!"
        case .happy: "기분 좋은가 봐요"
        case .excited: "온몸으로 신나게 표현해요!"
        }
    }

    var detail: String {
        switch self {
        case .surprised: "아직은 조금 어색해서 움찔했어요"
        case .happy: "꼬리를 살랑이며 손길을 기다려요"
        case .excited: "당신의 손길인 걸 알고 폴짝 뛰어요"
        }
    }
}

enum PetAction: Equatable {
    case walkStart
    case buttPatSurprised
    case buttPatHappy
    case buttPatExcited
    case wave
    case spin
    case specialTrick
}

struct ButtPatResult: Equatable {
    let reaction: ButtPatReaction
    let intimacyReward: Int
    let rewardCooldownRemaining: TimeInterval
}

enum CuteTrick: String, CaseIterable, Identifiable {
    case wave
    case spin
    case special

    var id: String { rawValue }

    var unlock: PetUnlock {
        switch self {
        case .wave: .cuteTrickWave
        case .spin: .cuteTrickSpin
        case .special: .cuteTrickSpecial
        }
    }

    var title: String {
        switch self {
        case .wave: "손 흔들기"
        case .spin: "빙글 돌기"
        case .special: "특별한 애정 표현"
        }
    }

    var symbol: String {
        switch self {
        case .wave: "hand.wave.fill"
        case .spin: "arrow.trianglehead.2.clockwise.rotate.90"
        case .special: "heart.circle.fill"
        }
    }

    var action: PetAction {
        switch self {
        case .wave: .wave
        case .spin: .spin
        case .special: .specialTrick
        }
    }
}

struct CuteTrickResult: Equatable {
    let trick: CuteTrick
    let intimacyReward: Int
    let rewardCooldownRemaining: TimeInterval
}
