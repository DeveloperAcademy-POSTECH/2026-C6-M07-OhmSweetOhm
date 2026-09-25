import SwiftUI

struct OSOHomeCharacterRealityView: View {
    let activity: OSOHomeActivity

    var body: some View {
        Image("SheepHome")
            .resizable()
            .scaledToFit()
            .scaleEffect(x: horizontalScale, y: verticalScale)
            .rotationEffect(tilt)
            .offset(y: verticalOffset)
            .shadow(color: .black.opacity(0.22), radius: 4, y: 3)
            .animation(.easeInOut(duration: 0.45), value: activity)
    }

    private var horizontalScale: CGFloat {
        activity == .playing ? 1.08 : 1
    }

    private var verticalScale: CGFloat {
        switch activity {
        case .measuringHeight, .stretching:
            1.14
        case .sleeping:
            0.90
        default:
            1
        }
    }

    private var tilt: Angle {
        switch activity {
        case .walking, .displayingPottery:
            .degrees(7)
        case .eating, .findingSnack, .makingPottery:
            .degrees(-9)
        case .showering, .stackingGrass:
            .degrees(5)
        case .sleeping:
            .degrees(14)
        case .playing:
            .degrees(-7)
        case .measuringHeight, .stretching:
            .zero
        }
    }

    private var verticalOffset: CGFloat {
        switch activity {
        case .playing, .walking:
            -5
        case .sleeping, .eating, .findingSnack:
            5
        default:
            0
        }
    }
}
