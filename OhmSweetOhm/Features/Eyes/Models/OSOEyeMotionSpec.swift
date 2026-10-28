import CoreGraphics
import Foundation

enum OSOEyeMotionCurve: Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut

    nonisolated func progress(at time: Double) -> CGFloat {
        let x = min(max(time, 0), 1)
        if x == 0 || x == 1 { return CGFloat(x) }
        let controls: (Double, Double, Double, Double)
        switch self {
        case .linear: return CGFloat(x)
        case .easeIn: controls = (0.42, 0, 1, 1)
        case .easeOut: controls = (0, 0, 0.58, 1)
        case .easeInOut: controls = (0.42, 0, 0.58, 1)
        }
        func cubic(_ t: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t
        }
        var low = 0.0
        var high = 1.0
        for _ in 0 ..< 20 {
            let mid = (low + high) / 2
            if cubic(mid, controls.0, controls.2) < x { low = mid } else { high = mid }
        }
        return CGFloat(cubic((low + high) / 2, controls.1, controls.3))
    }
}

enum OSOBlinkPresentationPhase: Sendable {
    case generalClosing
    case generalOpening
    case transition
}

enum OSOEmotionEnterTransitionStyle: Sendable {
    case closeEyes
    case blinkSwap(OSOBlinkSwapMotionSpec)
}

struct OSOBlinkSwapMotionSpec: Sendable {
    let closeDuration: TimeInterval
    let closedHoldDuration: TimeInterval
    let openDuration: TimeInterval

    var totalDuration: TimeInterval {
        closeDuration + closedHoldDuration + openDuration
    }

    static let positiveReaction = OSOBlinkSwapMotionSpec(
        closeDuration: 0.12,
        closedHoldDuration: 0.075,
        openDuration: 0.22
    )

    static let emotionToIdle = OSOBlinkSwapMotionSpec(
        closeDuration: 0.12,
        closedHoldDuration: 0.075,
        openDuration: 0.26
    )

    static let surprised = OSOBlinkSwapMotionSpec(closeDuration: 0.07, closedHoldDuration: 0.075, openDuration: 0.12)
    static let questioned = OSOBlinkSwapMotionSpec(closeDuration: 0.10, closedHoldDuration: 0.075, openDuration: 0.24)
    static let disappointed = OSOBlinkSwapMotionSpec(closeDuration: 0.17, closedHoldDuration: 0.12, openDuration: 0.38)
    static let angry = OSOBlinkSwapMotionSpec(closeDuration: 0.10, closedHoldDuration: 0.10, openDuration: 0.19)
    static let dizzy = OSOBlinkSwapMotionSpec(closeDuration: 0.12, closedHoldDuration: 0.12, openDuration: 0.28)
    static let explicitIdle = OSOBlinkSwapMotionSpec(closeDuration: 0.10, closedHoldDuration: 0.075, openDuration: 0.20)

}

struct OSOEyeMotionSpec: Sendable {
    let enterTransitionStyle: OSOEmotionEnterTransitionStyle
    let enterDuration: TimeInterval
    let totalDuration: TimeInterval
    let fullyPresentedDuration: TimeInterval
    let emotionBlinkCount: ClosedRange<Int>
    let emotionBlinkInterval: ClosedRange<TimeInterval>?
    let finalHoldDuration: TimeInterval
    let enterCurve: OSOEyeMotionCurve
    let includesTensionJitter: Bool

    static func spec(for emotion: OSOEmotion) -> OSOEyeMotionSpec {
        // Total durations include entry. Firmware starts at the closed-pose
        // publication, with its remaining timeline matched to the eye sequence.
        switch emotion {
        case .idle:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.explicitIdle),
                enterDuration: OSOBlinkSwapMotionSpec.explicitIdle.totalDuration,
                totalDuration: OSOBlinkSwapMotionSpec.explicitIdle.totalDuration,
                fullyPresentedDuration: 0,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .greeting, .happy, .expectation:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.positiveReaction),
                enterDuration: OSOBlinkSwapMotionSpec.positiveReaction.totalDuration,
                totalDuration: 2.50,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .surprised:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.surprised),
                enterDuration: OSOBlinkSwapMotionSpec.surprised.totalDuration,
                totalDuration: 2.30,
                fullyPresentedDuration: 0.85,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .questioned:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.questioned),
                enterDuration: OSOBlinkSwapMotionSpec.questioned.totalDuration,
                totalDuration: OSOBlinkSwapMotionSpec.questioned.totalDuration + OSOBlinkMotionSpec.standard.totalDuration + 0.22 + 4 + OSOBlinkSwapMotionSpec.emotionToIdle.totalDuration,
                fullyPresentedDuration: 0,
                emotionBlinkCount: 2 ... 2,
                emotionBlinkInterval: 0.22 ... 0.22,
                finalHoldDuration: 4,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .disappointed:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.disappointed),
                enterDuration: OSOBlinkSwapMotionSpec.disappointed.totalDuration,
                totalDuration: 3.80,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.45,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .angry:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.angry),
                enterDuration: OSOBlinkSwapMotionSpec.angry.totalDuration,
                totalDuration: 3.00,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: true
            )
        case .dizzy:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.dizzy), enterDuration: OSOBlinkSwapMotionSpec.dizzy.totalDuration, totalDuration: 3.80,
                fullyPresentedDuration: 2.4, emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil, finalHoldDuration: 0.4,
                enterCurve: .easeInOut, includesTensionJitter: false
            )
        case .closedDownFast, .closedDownSlow, .closedUp:
            OSOEyeMotionSpec(
                enterTransitionStyle: .closeEyes,
                enterDuration: emotion == .closedDownSlow ? 0.85 : (emotion == .closedUp ? 0.22 : 0.12),
                totalDuration: emotion == .closedDownSlow ? 3.8 : 2.5,
                fullyPresentedDuration: 0, emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil, finalHoldDuration: 0.4,
                enterCurve: emotion == .closedDownSlow ? .easeInOut : .easeOut,
                includesTensionJitter: false
            )
        }
    }
}

struct OSOBlinkMotionSpec: Sendable {
    enum Activity { case relaxed, attentive, sleepy }
    let idleInterval: ClosedRange<TimeInterval>
    let closeDuration: TimeInterval
    let closedHoldDuration: TimeInterval
    let openDuration: TimeInterval
    let emotionBlinkInterval: ClosedRange<TimeInterval>

    var totalDuration: TimeInterval { closeDuration + closedHoldDuration + openDuration }

    func adjusted(for activity: Activity) -> Self {
        let intervalScale: Double = activity == .attentive ? 1.25 : (activity == .sleepy ? 1.5 : 1)
        let motionScale: Double = activity == .sleepy ? 1.6 : 1
        return Self(idleInterval: (idleInterval.lowerBound * intervalScale) ... (idleInterval.upperBound * intervalScale),
                    closeDuration: closeDuration * motionScale,
                    closedHoldDuration: closedHoldDuration,
                    openDuration: openDuration * motionScale,
                    emotionBlinkInterval: emotionBlinkInterval)
    }

    static let standard = OSOBlinkMotionSpec(
        idleInterval: 3 ... 5,
        closeDuration: 0.12,
        closedHoldDuration: 0.075,
        openDuration: 0.22,
        emotionBlinkInterval: 0.45 ... 0.85
    )
}

struct OSOTensionMotionSpec: Sendable {
    let designSpaceOffsets: [CGFloat]
    let stepDuration: TimeInterval

    static let angry = OSOTensionMotionSpec(
        designSpaceOffsets: [2.5, -2.5, 1.75, 0],
        stepDuration: 0.045
    )
}

struct OSOEyelidMotionSpec: Sendable {
    let hiddenTranslationY: CGFloat

    static func spec(for role: OSOEmotionOverlayRole) -> OSOEyelidMotionSpec {
        switch role {
        case .positiveLower:
            OSOEyelidMotionSpec(hiddenTranslationY: 180)
        case .positiveUpper:
            OSOEyelidMotionSpec(hiddenTranslationY: -300)
        case .disappointed:
            // The flattened path's lower control points already sit close to the
            // sclera boundary. A larger offset spends most of the animation fully
            // clipped, so begin immediately above the mask and expose the moving
            // edge throughout the enter transition.
            OSOEyelidMotionSpec(hiddenTranslationY: -55)
        case .angry:
            OSOEyelidMotionSpec(hiddenTranslationY: -170)
        }
    }
}
