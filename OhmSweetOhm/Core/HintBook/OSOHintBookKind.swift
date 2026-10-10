import SwiftUI

enum OSOHintBookKind: Equatable {
    case microphoneCall
    case yampacaDidNotUnderstand
    case retryCall
    case startWalkVoice
    case retryWalkVoice
    case endWalk
    case trainingUnavailable
    case unknownTrainingCommand
    case retryTraining
    case teachPaw
    case showHand
    case askForPaw
    case retryPawTraining
    case rewardSuccess
    case pawTrainingCompleted
}

struct OSOHintBookContentView: View {
    let kind: OSOHintBookKind

    @ViewBuilder
    var body: some View {
        switch kind {
        case .microphoneCall:
            OSOMicrophoneCallHintBook()
        case .yampacaDidNotUnderstand:
            OSOYampacaDidNotUnderstandHintBook()
        case .retryCall:
            OSORetryCallHintBook()
        case .startWalkVoice:
            OSOStartWalkVoiceHintBook()
        case .retryWalkVoice:
            OSORetryWalkVoiceHintBook()
        case .endWalk:
            OSOEndWalkHintBook()
        case .trainingUnavailable:
            OSOTrainingUnavailableHintBook()
        case .unknownTrainingCommand:
            OSOUnknownTrainingCommandHintBook()
        case .retryTraining:
            OSORetryTrainingHintBook()
        case .teachPaw:
            OSOTeachPawHintBook()
        case .showHand:
            OSOShowHandHintBook()
        case .askForPaw:
            OSOAskForPawHintBook()
        case .retryPawTraining:
            OSORetryPawTrainingHintBook()
        case .rewardSuccess:
            OSORewardSuccessHintBook()
        case .pawTrainingCompleted:
            OSOPawTrainingCompletedHintBook()
        }
    }
}

struct OSOHintBookOverlay: View {
    let kind: OSOHintBookKind

    var body: some View {
        GeometryReader { geometry in
            OSOHintBookContentView(kind: kind)
                .position(
                    x: geometry.size.width / 2,
                    y: geometry.size.height * 0.58
                )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
