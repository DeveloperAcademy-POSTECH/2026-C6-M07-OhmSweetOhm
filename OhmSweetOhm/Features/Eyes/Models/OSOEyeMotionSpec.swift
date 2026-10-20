import CoreGraphics
import Foundation

enum OSOEyeMotionCurve: Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut
}

enum OSOBlinkPresentationPhase: Sendable {
    case generalClosing
    case generalOpening
    case transition
}

enum OSOEmotionEnterTransitionStyle: Sendable {
    case morph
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
        closeDuration: 0.16,
        closedHoldDuration: 0.06,
        openDuration: 0.20
    )

    static let emotionToIdle = OSOBlinkSwapMotionSpec(
        closeDuration: 0.16,
        closedHoldDuration: 0.06,
        openDuration: 0.20
    )

    // Explicit Idle has a 200ms firmware timeline, so use a compact blink-swap
    // that still changes the eye configuration only while both eyes are closed.
    static let explicitIdle = OSOBlinkSwapMotionSpec(
        closeDuration: 0.075,
        closedHoldDuration: 0.025,
        openDuration: 0.10
    )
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
        // Temporary eye-only UX timings. These intentionally run longer than
        // the current ear/arm firmware keyframe timelines and should be
        // revisited when the shared character timeline is tuned again.
        switch emotion {
        case .idle:
            OSOEyeMotionSpec(
                enterTransitionStyle: .morph,
                enterDuration: 0,
                totalDuration: 0.20,
                fullyPresentedDuration: 0,
                emotionBlinkCount: 0 ... 0,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .greeting, .happy:
            OSOEyeMotionSpec(
                enterTransitionStyle: .blinkSwap(.positiveReaction),
                enterDuration: OSOBlinkSwapMotionSpec.positiveReaction.totalDuration,
                totalDuration: 2.50,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 2 ... 3,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .surprised:
            OSOEyeMotionSpec(
                enterTransitionStyle: .morph,
                enterDuration: 0.40,
                totalDuration: 2.30,
                fullyPresentedDuration: 0.85,
                emotionBlinkCount: 1 ... 3,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .questioned:
            OSOEyeMotionSpec(
                enterTransitionStyle: .morph,
                enterDuration: 0.50,
                totalDuration: 2.50,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 2 ... 3,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .disappointed:
            OSOEyeMotionSpec(
                enterTransitionStyle: .morph,
                enterDuration: 0.70,
                totalDuration: 3.80,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 1 ... 3,
                emotionBlinkInterval: nil,
                finalHoldDuration: 0.45,
                enterCurve: .easeInOut,
                includesTensionJitter: false
            )
        case .angry:
            OSOEyeMotionSpec(
                enterTransitionStyle: .morph,
                enterDuration: 0.65,
                totalDuration: 3.00,
                fullyPresentedDuration: 0.35,
                emotionBlinkCount: 2 ... 2,
                // Keep Angry visible between two blinks while preserving its
                // final hold and the complete deadline-bound exit transition.
                emotionBlinkInterval: 0.28 ... 0.38,
                finalHoldDuration: 0.40,
                enterCurve: .easeInOut,
                includesTensionJitter: true
            )
        }
    }
}

struct OSOBlinkMotionSpec: Sendable {
    let idleInterval: ClosedRange<TimeInterval>
    let closeDuration: TimeInterval
    let closedHoldDuration: TimeInterval
    let openDuration: TimeInterval
    let emotionBlinkInterval: ClosedRange<TimeInterval>

    static let standard = OSOBlinkMotionSpec(
        idleInterval: 2 ... 4,
        closeDuration: 0.10,
        closedHoldDuration: 0.015,
        openDuration: 0.20,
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
