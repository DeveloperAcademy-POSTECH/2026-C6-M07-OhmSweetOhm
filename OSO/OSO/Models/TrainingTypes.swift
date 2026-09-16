import Foundation

enum IntimacyLevel: Int, CaseIterable, Identifiable {
    case level1 = 1
    case level2 = 2
    case level3 = 3

    var id: Int { rawValue }

    static let minimumXP = 0
    static let maximumXP = 100

    static func level(forXP xp: Int) -> IntimacyLevel {
        switch min(maximumXP, max(minimumXP, xp)) {
        case 0..<30:
            .level1
        case 30..<70:
            .level2
        default:
            .level3
        }
    }

    var requiredXP: Int {
        switch self {
        case .level1: 0
        case .level2: 30
        case .level3: 70
        }
    }

    var nextThreshold: Int {
        switch self {
        case .level1: 30
        case .level2: 70
        case .level3: Self.maximumXP
        }
    }

    var title: String {
        switch self {
        case .level1: "알아가는 중"
        case .level2: "친해지는 중"
        case .level3: "마음을 나눈 단짝"
        }
    }
}

enum TrainingType: String, CaseIterable, Identifiable {
    case walk
    case buttPat
    case cuteTrick

    var id: String { rawValue }
}

enum PetUnlock: String, CaseIterable, Identifiable {
    case buttPatLevel2
    case buttPatLevel3
    case cuteTrickWave
    case cuteTrickSpin
    case cuteTrickSpecial

    var id: String { rawValue }

    var requiredLevel: IntimacyLevel {
        switch self {
        case .buttPatLevel2, .cuteTrickSpin:
            .level2
        case .buttPatLevel3, .cuteTrickSpecial:
            .level3
        case .cuteTrickWave:
            .level1
        }
    }

    var requiredIntimacy: Int { requiredLevel.requiredXP }

    var requirementDescription: String {
        requiredLevel == .level1
            ? "처음부터 사용할 수 있어요"
            : "친밀도 Lv.\(requiredLevel.rawValue) 필요"
    }
}

struct PetUnlockPresentation: Identifiable, Equatable {
    let level: IntimacyLevel

    var id: Int { level.rawValue }
    var title: String { "새로운 반응을 배웠어요!" }

    var unlockedItems: [String] {
        switch level {
        case .level1:
            []
        case .level2:
            ["궁디팡팡 Lv.2 · 좋아해요", "예쁜짓 · 빙글 돌기"]
        case .level3:
            ["궁디팡팡 Lv.3 · 신나게 폴짝", "예쁜짓 · 특별한 애정 표현"]
        }
    }
}
