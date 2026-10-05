enum PetCamOnboardingStep {
    case microphoneExplanation
    case microphonePrompt
    case microphoneCalling
    case sheepGreeting
    case snackDrag
    case snackSelection
    case hidden

    var microphoneMessage: String? {
        switch self {
        case .microphoneExplanation:
            "마이크를 누른채\n양파카에게 말할 수 있어요"
        case .microphonePrompt:
            "마이크를 누르고\n양파카를 불러보세요"
        case .microphoneCalling, .sheepGreeting, .snackDrag, .snackSelection, .hidden:
            nil
        }
    }

    var showsMicrophoneOverlay: Bool {
        switch self {
        case .microphoneExplanation, .microphonePrompt, .microphoneCalling:
            true
        case .sheepGreeting, .snackDrag, .snackSelection, .hidden:
            false
        }
    }

    var dimsMicrophoneOverlay: Bool {
        self != .microphoneCalling
    }

    var isActive: Bool {
        self != .hidden
    }
}
