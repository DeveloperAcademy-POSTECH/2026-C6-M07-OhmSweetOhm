import Foundation

nonisolated enum OSOFarmSoundCue: Equatable, CaseIterable {
    case silent, eating, happy, sleeping, neckStretch

    var resource: String? {
        switch self {
        case .silent: nil
        case .eating: "YampacaSnackEating"
        case .happy: "YampacaPettingHappy"
        case .sleeping: "YampacaVoice_closed-down-slow_1"
        case .neckStretch: "YampacaNeckCreak"
        }
    }
    var volume: Float {
        switch self {
        case .silent: 0
        case .eating: 0.65
        case .happy: 0.65
        case .sleeping: 0.40
        case .neckStretch: 0.55
        }
    }
    static func select(active: Bool, eating: Bool, sleeping: Bool, happy: Bool, stretching: Bool) -> Self {
        guard active else { return .silent }
        if eating { return .eating }
        if sleeping { return .sleeping }
        if happy { return .happy }
        return stretching ? .neckStretch : .silent
    }
}
