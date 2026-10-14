enum PetCamHandTrainingPhase: Equatable {
    case idle
    case observing
    case offering
    case tracking
    case pawOffered
    case success
    case mastered

    var isActive: Bool { self != .idle }
    var detectsHand: Bool {
        switch self {
        case .offering, .tracking, .pawOffered: true
        case .idle, .observing, .success, .mastered: false
        }
    }
}

enum PetCamHandCommandTrainingStage: Equatable {
    case idle
    case intro
    case waitingForSnack
    case waitingForCommand
    case pawOffered
    case rewarded
}
