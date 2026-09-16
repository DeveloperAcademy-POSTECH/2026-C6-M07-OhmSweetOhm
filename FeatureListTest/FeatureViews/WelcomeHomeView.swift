import SwiftUI
import RealityKit
import CoreHaptics

enum GreetingPhase: CaseIterable {
    case idle, notice, react, approach, arrive, shake, settled

    var accessibilityDescription: String {
        switch self {
        case .idle: "편안히 쉬고 있습니다"
        case .notice: "사용자를 알아보고 고개를 들고 있습니다"
        case .react: "반가워서 일어나고 있습니다"
        case .approach: "사용자에게 다가오고 있습니다"
        case .arrive: "사용자 앞에 도착했습니다"
        case .shake: "기쁜 마음으로 몸을 털고 있습니다"
        case .settled: "사용자를 바라보며 곁에 머물고 있습니다"
        }
    }
}

enum GreetingRestPose: Int, CaseIterable {
    case lying, sittingAside, backTurned

    static func random() -> GreetingRestPose {
        allCases.randomElement() ?? .lying
    }
}

/// 사용자 테스트에서 연출을 조정할 때 이 테이블의 값만 바꾼다.
struct GreetingTiming {
    struct HapticCue {
        let time: TimeInterval
        let intensity: Float
        let sharpness: Float
    }

    // MARK: - 비트 시작 시각과 지속 시간
    static let idleStart: TimeInterval = 0.0
    static let idleDuration: TimeInterval = 0.8
    static let noticeStart = idleStart + idleDuration
    static let noticeDuration: TimeInterval = 0.2
    static let reactStart = noticeStart + noticeDuration
    static let reactDuration: TimeInterval = 0.2
    static let approachStart = reactStart + reactDuration
    static let approachDuration: TimeInterval = 1.2
    static let arriveStart = approachStart + approachDuration
    static let arriveDuration: TimeInterval = 0.3
    static let shakeStart = arriveStart + arriveDuration
    static let shakeDuration: TimeInterval = 0.4
    static let settledStart = shakeStart + shakeDuration
    static let uiStart: TimeInterval = 3.8
    static let uiFadeDuration: TimeInterval = 0.5

    // MARK: - 대기와 인지
    static let breathingPeriod: TimeInterval = 2.4
    static let breathingScaleAmplitude: Float = 0.02
    static let idleTwitchTime: TimeInterval = 0.4
    static let idleTwitchDuration: TimeInterval = 0.18
    static let idleTwitchAngle: Float = 3.0 * .pi / 180.0
    static let noticeHeadLiftAngle: Float = -14.0 * .pi / 180.0

    // MARK: - 세 가지 대기 자세
    // Z가 작을수록 카메라에서 멀다. 세 자세 모두 정면을 피한 상태로 시작한다.
    static let lyingPosition = SIMD3<Float>(-0.08, -0.55, -1.08)
    static let lyingRotation = SIMD3<Float>(-11.0 * .pi / 180.0, 150.0 * .pi / 180.0, 0.0)
    static let lyingScale = SIMD3<Float>(repeating: 0.78)
    static let sittingPosition = SIMD3<Float>(0.08, -0.55, -1.02)
    static let sittingRotation = SIMD3<Float>(-3.0 * .pi / 180.0, 120.0 * .pi / 180.0, 2.0 * .pi / 180.0)
    static let sittingScale = SIMD3<Float>(repeating: 0.80)
    static let backPosition = SIMD3<Float>(0.02, -0.55, -0.98)
    static let backRotation = SIMD3<Float>(0.0, 180.0 * .pi / 180.0, 0.0)
    static let backScale = SIMD3<Float>(repeating: 0.80)

    // MARK: - 반응과 접근
    static let reactEndPosition = SIMD3<Float>(0.0, -0.55, -0.90)
    static let reactEndRotation = SIMD3<Float>(0.0, 0.0, 0.0)
    static let reactEndScale = SIMD3<Float>(repeating: 0.82)
    static let lyingRiseLift: Float = 0.10
    static let sittingRiseLean: Float = -5.0 * .pi / 180.0
    static let backTurnLean: Float = 5.0 * .pi / 180.0
    static let approachEndZ: Float = 0.04
    static let approachEndScale: Float = 1.0
    static let approachSwayAngle: Float = 4.0 * .pi / 180.0
    static let approachSwayCycles: Float = 2.0
    static let hopApexTime: TimeInterval = 1.8
    static let hopHalfDuration: TimeInterval = 0.22
    static let hopHeight: Float = 0.16
    static let landingTime: TimeInterval = 2.02
    static let landingSquashDuration: TimeInterval = 0.16
    static let landingVerticalScale: Float = 0.90
    static let landingHorizontalScale: Float = 1.06

    // MARK: - 도착, 털기, 지속
    static let arriveEndZ: Float = 0.14
    static let arriveYaw: Float = 7.0 * .pi / 180.0
    static let shakeFrequency: Float = 18.0
    static let shakeAngle: Float = 6.0 * .pi / 180.0
    static let settledMicroSwayPeriod: TimeInterval = 3.2
    static let settledMicroSwayAngle: Float = 0.7 * .pi / 180.0
    static let settledMicroTravel: Float = 0.008
    static let settledVariationPeriod: TimeInterval = 4.0
    static let settledVariationDelay: TimeInterval = 0.65
    static let settledVariationDuration: TimeInterval = 1.25
    static let settledHeadTiltAngle: Float = 10.0 * .pi / 180.0
    static let settledSpinAngle: Float = 2.0 * .pi

    // MARK: - 그림자
    static let shadowGroundY: Float = -0.56
    static let shadowZOffset: Float = -0.01
    static let shadowIdleScale = SIMD2<Float>(1.0, 0.42)
    static let shadowReactScale = SIMD2<Float>(0.95, 0.40)
    static let shadowApproachScale = SIMD2<Float>(0.60, 0.28)
    static let shadowIdleOpacity: Float = 0.12
    static let shadowApproachOpacity: Float = 0.30
    static let shadowArriveOpacity: Float = 0.35
    static let shadowLandingOpacity: Float = 0.45
    static let shadowLandingFlashDuration: TimeInterval = 1.0 / 60.0
    static let shadowShakeAmount: Float = 0.025
    static let shadowMeshSize: Float = 1.0
    static let shadowCornerRadius: Float = 0.5

    // MARK: - 탭과 Reduce Motion
    static let tapLeanDuration: TimeInterval = 0.46
    static let tapLeanAngle: Float = 7.0 * .pi / 180.0
    static let tapHapticIntensity: Float = 0.30
    static let tapHapticSharpness: Float = 0.45
    static let reducedMotionFactor: Float = 0.42
    static let reducedHapticFactor: Float = 0.70

    // MARK: - 햅틱 큐
    static let hapticGraceInterval: TimeInterval = 0.12
    static let hapticCues: [HapticCue] = [
        .init(time: 0.20, intensity: 0.12, sharpness: 0.20),
        .init(time: 0.50, intensity: 0.12, sharpness: 0.20),
        .init(time: 1.05, intensity: 0.50, sharpness: 0.60),
        .init(time: 1.40, intensity: 0.25, sharpness: 0.35),
        .init(time: 1.65, intensity: 0.32, sharpness: 0.38),
        .init(time: 1.90, intensity: 0.39, sharpness: 0.41),
        .init(time: 2.15, intensity: 0.45, sharpness: 0.44),
        .init(time: 2.50, intensity: 0.70, sharpness: 0.30),
        .init(time: 2.80, intensity: 0.15, sharpness: 0.80),
        .init(time: 2.90, intensity: 0.15, sharpness: 0.80),
        .init(time: 3.00, intensity: 0.15, sharpness: 0.80)
    ]

    // MARK: - 씬, 카메라, 조명, 폴백 모델
    static let modelFileName = "Sheep"
    static let modelFileExtension = "usdz"
    // 화면에서 보이는 모델 전체 크기. 1.0 대비 약 2/3 크기로 정규화한다.
    static let modelCanonicalHeight: Float = 0.67
    static let cameraPosition = SIMD3<Float>(0.0, 0.55, 2.75)
    static let cameraTarget = SIMD3<Float>(0.0, -0.05, -0.10)
    static let cameraFieldOfView: Float = 39.0
    static let lightPosition = SIMD3<Float>(-1.8, 2.8, 2.2)
    static let lightTarget = SIMD3<Float>(0.0, -0.15, 0.0)
    static let directionalLightIntensity: Float = 2_250.0
    static let fallbackBodyHeight: Float = 0.72
    static let fallbackBodyRadius: Float = 0.30
    static let fallbackHeadRadius: Float = 0.24
    static let fallbackHeadPosition = SIMD3<Float>(0.0, 0.25, 0.27)
    static let fallbackEarRadius: Float = 0.085
    static let fallbackEarScale = SIMD3<Float>(0.65, 1.65, 0.55)
    static let fallbackLeftEarPosition = SIMD3<Float>(-0.15, 0.22, 0.0)
    static let fallbackRightEarPosition = SIMD3<Float>(0.15, 0.22, 0.0)
    static let fallbackEyeRadius: Float = 0.026
    static let fallbackLeftEyePosition = SIMD3<Float>(-0.075, 0.035, 0.225)
    static let fallbackRightEyePosition = SIMD3<Float>(0.075, 0.035, 0.225)

    // MARK: - 하단 UI
    static let bottomControlWidth: CGFloat = 56.0
    static let bottomControlHeight: CGFloat = 34.0
    static let bottomControlBottomPadding: CGFloat = 26.0
    static let bottomControlIconSize: CGFloat = 15.0
    static let bottomControlOpacity: Double = 0.72
    static let debugButtonTopPadding: CGFloat = 10.0
    static let debugButtonTrailingPadding: CGFloat = 16.0
}

struct GreetingPose {
    var position: SIMD3<Float>
    var rotation: SIMD3<Float>
    var scale: SIMD3<Float>
    var headPitch: Float
    var headRoll: Float
    var shadowScale: SIMD2<Float>
    var shadowOpacity: Float
}

enum Easing {
    static func clamp01(_ value: Float) -> Float { min(max(value, 0.0), 1.0) }

    static func easeOutCubic(_ value: Float) -> Float {
        let t = 1.0 - clamp01(value)
        return 1.0 - t * t * t
    }

    static func easeInOutCubic(_ value: Float) -> Float {
        let t = clamp01(value)
        if t < 0.5 { return 4.0 * t * t * t }
        let shifted = -2.0 * t + 2.0
        return 1.0 - shifted * shifted * shifted / 2.0
    }

    static func overshoot(_ value: Float) -> Float {
        let t = clamp01(value) - 1.0
        let strength: Float = 1.70158
        return 1.0 + (strength + 1.0) * t * t * t + strength * t * t
    }

    static func smoothPulse(_ time: TimeInterval, center: TimeInterval, duration: TimeInterval) -> Float {
        let half = duration / 2.0
        guard half > 0.0 else { return 0.0 }
        let distance = abs(time - center) / half
        guard distance < 1.0 else { return 0.0 }
        return easeInOutCubic(Float(1.0 - distance))
    }
}

enum PoseSolver {
    static func phase(at elapsed: TimeInterval) -> GreetingPhase {
        switch elapsed {
        case ..<GreetingTiming.noticeStart: .idle
        case ..<GreetingTiming.reactStart: .notice
        case ..<GreetingTiming.approachStart: .react
        case ..<GreetingTiming.arriveStart: .approach
        case ..<GreetingTiming.shakeStart: .arrive
        case ..<GreetingTiming.settledStart: .shake
        default: .settled
        }
    }

    static func pose(
        at elapsed: TimeInterval,
        restPose: GreetingRestPose,
        reduceMotion: Bool,
        tapDirection: Float,
        tapElapsed: TimeInterval?
    ) -> GreetingPose {
        let motion = reduceMotion ? GreetingTiming.reducedMotionFactor : 1.0
        var result: GreetingPose
        switch phase(at: elapsed) {
        case .idle: result = idlePose(at: elapsed, restPose: restPose, motion: motion)
        case .notice: result = noticePose(at: elapsed, restPose: restPose, motion: motion)
        case .react: result = reactPose(at: elapsed, restPose: restPose, motion: motion)
        case .approach: result = approachPose(at: elapsed, motion: motion)
        case .arrive: result = arrivePose(at: elapsed, motion: motion)
        case .shake: result = shakePose(at: elapsed, motion: motion)
        case .settled: result = settledPose(at: elapsed, restPose: restPose, motion: motion)
        }

        if let tapElapsed, tapElapsed >= 0.0, tapElapsed <= GreetingTiming.tapLeanDuration {
            let progress = Float(tapElapsed / GreetingTiming.tapLeanDuration)
            let pulse = sin(.pi * progress)
            result.rotation.z += tapDirection * GreetingTiming.tapLeanAngle * pulse * motion
            result.position.x += tapDirection * GreetingTiming.settledMicroTravel * pulse * motion
        }
        return result
    }

    static func uiOpacity(at elapsed: TimeInterval) -> Double {
        Double(Easing.easeOutCubic(Float((elapsed - GreetingTiming.uiStart) / GreetingTiming.uiFadeDuration)))
    }

    private static func idlePose(at elapsed: TimeInterval, restPose: GreetingRestPose, motion: Float) -> GreetingPose {
        var pose = restingPose(restPose)
        let breathPhase = Float(elapsed / GreetingTiming.breathingPeriod) * 2.0 * .pi
        pose.scale.y *= 1.0 + sin(breathPhase) * GreetingTiming.breathingScaleAmplitude * motion
        let twitch = Easing.smoothPulse(elapsed, center: GreetingTiming.idleTwitchTime, duration: GreetingTiming.idleTwitchDuration) * motion
        switch restPose {
        case .lying: pose.headRoll = GreetingTiming.idleTwitchAngle * twitch
        case .sittingAside: pose.rotation.z += GreetingTiming.idleTwitchAngle * twitch
        case .backTurned: pose.rotation.y += GreetingTiming.idleTwitchAngle * twitch
        }
        return pose
    }

    private static func noticePose(at elapsed: TimeInterval, restPose: GreetingRestPose, motion: Float) -> GreetingPose {
        // 인지 비트: 몸과 숨은 완전히 멈추고 고개만 든다.
        var pose = restingPose(restPose)
        let progress = normalized(elapsed, start: GreetingTiming.noticeStart, duration: GreetingTiming.noticeDuration)
        pose.headPitch = GreetingTiming.noticeHeadLiftAngle * Easing.easeOutCubic(progress) * motion
        return pose
    }

    private static func reactPose(at elapsed: TimeInterval, restPose: GreetingRestPose, motion: Float) -> GreetingPose {
        // 반응 비트: 대기 자세마다 서로 다른 방식으로 일어나 정면을 향한다.
        let start = restingPose(restPose)
        let progress = normalized(elapsed, start: GreetingTiming.reactStart, duration: GreetingTiming.reactDuration)
        let eased = Easing.easeOutCubic(progress)
        var end = standardPose(
            position: GreetingTiming.reactEndPosition,
            rotation: GreetingTiming.reactEndRotation,
            scale: GreetingTiming.reactEndScale,
            shadowScale: GreetingTiming.shadowReactScale,
            shadowOpacity: GreetingTiming.shadowIdleOpacity
        )
        end.headPitch = GreetingTiming.noticeHeadLiftAngle * (1.0 - eased) * motion
        var pose = interpolate(start, end, eased)
        switch restPose {
        case .lying: pose.position.y += sin(.pi * eased) * GreetingTiming.lyingRiseLift * motion
        case .sittingAside: pose.rotation.x += sin(.pi * eased) * GreetingTiming.sittingRiseLean * motion
        case .backTurned: pose.rotation.z += sin(.pi * eased) * GreetingTiming.backTurnLean * motion
        }
        return pose
    }

    private static func approachPose(at elapsed: TimeInterval, motion: Float) -> GreetingPose {
        // 접근 비트: ease-in-out으로 급가속한 뒤 감속하며 전진한다.
        let raw = normalized(elapsed, start: GreetingTiming.approachStart, duration: GreetingTiming.approachDuration)
        let travel = Easing.easeInOutCubic(raw)
        let startZ = GreetingTiming.approachEndZ + (GreetingTiming.reactEndPosition.z - GreetingTiming.approachEndZ) * motion
        let scaleValue = mix(GreetingTiming.reactEndScale.x, GreetingTiming.approachEndScale, travel)
        let sway = sin(raw * GreetingTiming.approachSwayCycles * 2.0 * .pi) * GreetingTiming.approachSwayAngle * motion
        let hop = parabolicPulse(elapsed, center: GreetingTiming.hopApexTime, halfDuration: GreetingTiming.hopHalfDuration)
        let squash = Easing.smoothPulse(elapsed, center: GreetingTiming.landingTime, duration: GreetingTiming.landingSquashDuration) * motion
        var scale = SIMD3<Float>(repeating: scaleValue)
        scale.x *= mix(1.0, GreetingTiming.landingHorizontalScale, squash)
        scale.z *= mix(1.0, GreetingTiming.landingHorizontalScale, squash)
        scale.y *= mix(1.0, GreetingTiming.landingVerticalScale, squash)
        return GreetingPose(
            position: SIMD3<Float>(0.0, GreetingTiming.reactEndPosition.y + hop * GreetingTiming.hopHeight * motion, mix(startZ, GreetingTiming.approachEndZ, travel)),
            rotation: SIMD3<Float>(0.0, 0.0, sway), scale: scale, headPitch: 0.0, headRoll: 0.0,
            shadowScale: mix(GreetingTiming.shadowReactScale, GreetingTiming.shadowApproachScale, travel),
            shadowOpacity: mix(GreetingTiming.shadowIdleOpacity, GreetingTiming.shadowApproachOpacity, travel)
        )
    }

    private static func arrivePose(at elapsed: TimeInterval, motion: Float) -> GreetingPose {
        // 도착 비트: 목표를 지나쳤다가 7도 비껴선 위치로 되돌아온다.
        let raw = normalized(elapsed, start: GreetingTiming.arriveStart, duration: GreetingTiming.arriveDuration)
        let eased = Easing.overshoot(raw)
        let flash = elapsed - GreetingTiming.arriveStart <= GreetingTiming.shadowLandingFlashDuration
        return GreetingPose(
            position: SIMD3<Float>(0.0, GreetingTiming.reactEndPosition.y, mix(GreetingTiming.approachEndZ, GreetingTiming.arriveEndZ, eased * motion)),
            rotation: SIMD3<Float>(0.0, GreetingTiming.arriveYaw * eased, 0.0),
            scale: SIMD3<Float>(repeating: GreetingTiming.approachEndScale), headPitch: 0.0, headRoll: 0.0,
            shadowScale: GreetingTiming.shadowApproachScale,
            shadowOpacity: flash ? GreetingTiming.shadowLandingOpacity : mix(GreetingTiming.shadowApproachOpacity, GreetingTiming.shadowArriveOpacity, Easing.easeOutCubic(raw))
        )
    }

    private static func shakePose(at elapsed: TimeInterval, motion: Float) -> GreetingPose {
        // 털기 비트: 18Hz 진동의 진폭이 끝으로 갈수록 사라진다.
        let raw = normalized(elapsed, start: GreetingTiming.shakeStart, duration: GreetingTiming.shakeDuration)
        let wave = sin(Float(elapsed - GreetingTiming.shakeStart) * GreetingTiming.shakeFrequency * 2.0 * .pi)
        let damped = wave * (1.0 - raw) * motion
        return GreetingPose(
            position: SIMD3<Float>(0.0, GreetingTiming.reactEndPosition.y, GreetingTiming.arriveEndZ),
            rotation: SIMD3<Float>(0.0, GreetingTiming.arriveYaw + GreetingTiming.shakeAngle * damped, 0.0),
            scale: SIMD3<Float>(repeating: GreetingTiming.approachEndScale), headPitch: 0.0, headRoll: 0.0,
            shadowScale: GreetingTiming.shadowApproachScale + SIMD2<Float>(abs(damped) * GreetingTiming.shadowShakeAmount, 0.0),
            shadowOpacity: GreetingTiming.shadowArriveOpacity
        )
    }

    private static func settledPose(at elapsed: TimeInterval, restPose: GreetingRestPose, motion: Float) -> GreetingPose {
        // 지속 비트: 숨과 미세 흔들림은 항상 유지되고, 4초마다 작은 변주가 생긴다.
        let local = elapsed - GreetingTiming.settledStart
        let breath = sin(Float(local / GreetingTiming.breathingPeriod) * 2.0 * .pi) * GreetingTiming.breathingScaleAmplitude * motion
        let micro = sin(Float(local / GreetingTiming.settledMicroSwayPeriod) * 2.0 * .pi) * motion
        var rotation = SIMD3<Float>(0.0, GreetingTiming.arriveYaw, GreetingTiming.settledMicroSwayAngle * micro)
        var headRoll: Float = 0.0
        let cycle = max(0, Int(local / GreetingTiming.settledVariationPeriod))
        let cycleTime = local.truncatingRemainder(dividingBy: GreetingTiming.settledVariationPeriod)
        let variation = normalized(cycleTime, start: GreetingTiming.settledVariationDelay, duration: GreetingTiming.settledVariationDuration)
        let active = cycleTime >= GreetingTiming.settledVariationDelay && cycleTime <= GreetingTiming.settledVariationDelay + GreetingTiming.settledVariationDuration
        if active {
            if variationChoice(cycle: cycle, restPose: restPose) {
                headRoll = sin(.pi * variation) * GreetingTiming.settledHeadTiltAngle * motion
            } else {
                rotation.y += GreetingTiming.settledSpinAngle * Easing.easeInOutCubic(variation) * motion
            }
        }
        return GreetingPose(
            position: SIMD3<Float>(GreetingTiming.settledMicroTravel * micro, GreetingTiming.reactEndPosition.y, GreetingTiming.arriveEndZ),
            rotation: rotation, scale: SIMD3<Float>(1.0, 1.0 + breath, 1.0), headPitch: 0.0, headRoll: headRoll,
            shadowScale: GreetingTiming.shadowApproachScale + SIMD2<Float>(abs(micro) * GreetingTiming.shadowShakeAmount, 0.0),
            shadowOpacity: GreetingTiming.shadowArriveOpacity
        )
    }

    private static func restingPose(_ restPose: GreetingRestPose) -> GreetingPose {
        switch restPose {
        case .lying:
            standardPose(position: GreetingTiming.lyingPosition, rotation: GreetingTiming.lyingRotation, scale: GreetingTiming.lyingScale, shadowScale: GreetingTiming.shadowIdleScale, shadowOpacity: GreetingTiming.shadowIdleOpacity)
        case .sittingAside:
            standardPose(position: GreetingTiming.sittingPosition, rotation: GreetingTiming.sittingRotation, scale: GreetingTiming.sittingScale, shadowScale: GreetingTiming.shadowIdleScale, shadowOpacity: GreetingTiming.shadowIdleOpacity)
        case .backTurned:
            standardPose(position: GreetingTiming.backPosition, rotation: GreetingTiming.backRotation, scale: GreetingTiming.backScale, shadowScale: GreetingTiming.shadowIdleScale, shadowOpacity: GreetingTiming.shadowIdleOpacity)
        }
    }

    private static func standardPose(position: SIMD3<Float>, rotation: SIMD3<Float>, scale: SIMD3<Float>, shadowScale: SIMD2<Float>, shadowOpacity: Float) -> GreetingPose {
        GreetingPose(position: position, rotation: rotation, scale: scale, headPitch: 0.0, headRoll: 0.0, shadowScale: shadowScale, shadowOpacity: shadowOpacity)
    }

    private static func interpolate(_ from: GreetingPose, _ to: GreetingPose, _ progress: Float) -> GreetingPose {
        GreetingPose(position: mix(from.position, to.position, progress), rotation: mix(from.rotation, to.rotation, progress), scale: mix(from.scale, to.scale, progress), headPitch: mix(from.headPitch, to.headPitch, progress), headRoll: mix(from.headRoll, to.headRoll, progress), shadowScale: mix(from.shadowScale, to.shadowScale, progress), shadowOpacity: mix(from.shadowOpacity, to.shadowOpacity, progress))
    }

    private static func normalized(_ time: TimeInterval, start: TimeInterval, duration: TimeInterval) -> Float {
        guard duration > 0.0 else { return 1.0 }
        return Easing.clamp01(Float((time - start) / duration))
    }

    private static func parabolicPulse(_ time: TimeInterval, center: TimeInterval, halfDuration: TimeInterval) -> Float {
        guard halfDuration > 0.0 else { return 0.0 }
        let distance = abs(time - center) / halfDuration
        guard distance < 1.0 else { return 0.0 }
        return 1.0 - Float(distance * distance)
    }

    private static func variationChoice(cycle: Int, restPose: GreetingRestPose) -> Bool {
        (cycle &* 31 &+ restPose.rawValue &* 17 &+ 7) % 3 != 0
    }

    private static func mix(_ from: Float, _ to: Float, _ progress: Float) -> Float { from + (to - from) * progress }
    private static func mix(_ from: SIMD2<Float>, _ to: SIMD2<Float>, _ progress: Float) -> SIMD2<Float> { from + (to - from) * progress }
    private static func mix(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ progress: Float) -> SIMD3<Float> { from + (to - from) * progress }
}

@MainActor
final class HapticPlayer {
    private var engine: CHHapticEngine?
    private var isRunning = false
    private var isStarting = false
    private var pendingEvents: [(intensity: Float, sharpness: Float)] = []

    init() { prepareEngine() }

    func playTransient(intensity: Float, sharpness: Float) {
        guard engine != nil else { return }
        if isRunning {
            playNow(intensity: intensity, sharpness: sharpness)
        } else {
            pendingEvents.append((intensity, sharpness))
            startEngineIfNeeded()
        }
    }

    private func prepareEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.isAutoShutdownEnabled = true
            engine.stoppedHandler = { [weak self] _ in
                Task { @MainActor in self?.markEngineStopped() }
            }
            engine.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.markEngineStopped()
                    self?.startEngineIfNeeded()
                }
            }
            self.engine = engine
            startEngineIfNeeded()
        } catch {
            engine = nil
        }
    }

    private func markEngineStopped() {
        isRunning = false
        isStarting = false
    }

    private func startEngineIfNeeded() {
        guard let engine, !isRunning, !isStarting else { return }
        isStarting = true
        engine.start { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                self.isStarting = false
                self.isRunning = error == nil
                guard error == nil else {
                    self.pendingEvents.removeAll()
                    return
                }
                let queued = self.pendingEvents
                self.pendingEvents.removeAll()
                for event in queued {
                    self.playNow(intensity: event.intensity, sharpness: event.sharpness)
                }
            }
        }
    }

    private func playNow(intensity: Float, sharpness: Float) {
        guard let engine else { return }
        do {
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ],
                relativeTime: CHHapticTimeImmediate
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            // 시뮬레이터·미지원 기기·엔진 중단은 시각 연출에 영향을 주지 않는다.
            isRunning = false
        }
    }
}

@MainActor
final class GreetingController: ObservableObject {
    @Published private(set) var phase: GreetingPhase = .idle
    private let haptics = HapticPlayer()
    private var startDate = Date()
    private var previousElapsed: TimeInterval = 0.0
    private var firedHapticIndices = Set<Int>()
    private(set) var tapDirection: Float = 0.0
    private(set) var tapDate: Date?

    func restart(at date: Date = Date()) {
        startDate = date
        previousElapsed = 0.0
        firedHapticIndices.removeAll()
        tapDirection = 0.0
        tapDate = nil
        phase = .idle
    }

    func elapsed(at date: Date) -> TimeInterval { max(0.0, date.timeIntervalSince(startDate)) }

    func update(at date: Date, reduceMotion: Bool) {
        let currentElapsed = elapsed(at: date)
        let currentPhase = PoseSolver.phase(at: currentElapsed)
        if phase != currentPhase { phase = currentPhase }

        for (index, cue) in GreetingTiming.hapticCues.enumerated()
        where !firedHapticIndices.contains(index) && previousElapsed < cue.time && currentElapsed >= cue.time {
            firedHapticIndices.insert(index)
            let isTimely = currentElapsed - cue.time <= GreetingTiming.hapticGraceInterval
            // 인지 비트에서는 늦게 도착한 대기 햅틱까지 포함해 완전히 침묵한다.
            if currentPhase != .notice, isTimely {
                let factor = reduceMotion ? GreetingTiming.reducedHapticFactor : 1.0
                haptics.playTransient(intensity: cue.intensity * factor, sharpness: cue.sharpness)
            }
        }
        previousElapsed = currentElapsed
    }

    func handleTap(horizontalDirection: Float, at date: Date, reduceMotion: Bool) {
        guard elapsed(at: date) > GreetingTiming.settledStart else { return }
        tapDirection = min(max(horizontalDirection, -1.0), 1.0)
        tapDate = date
        let factor = reduceMotion ? GreetingTiming.reducedHapticFactor : 1.0
        haptics.playTransient(intensity: GreetingTiming.tapHapticIntensity * factor, sharpness: GreetingTiming.tapHapticSharpness)
    }

    func tapElapsed(at date: Date) -> TimeInterval? { tapDate.map { date.timeIntervalSince($0) } }
}

struct WelcomeHomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var controller = GreetingController()
    @State private var restPose = GreetingRestPose.random()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.ignoresSafeArea()

            if #available(iOS 18.0, *) {
                greetingContent
            }

            #if DEBUG
            Button("다시") {
                restPose = .random()
                controller.restart()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(.top, GreetingTiming.debugButtonTopPadding)
            .padding(.trailing, GreetingTiming.debugButtonTrailingPadding)
            #endif
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { controller.restart() }
    }

    @available(iOS 18.0, *)
    private var greetingContent: some View {
        TimelineView(.animation) { timeline in
            let elapsed = controller.elapsed(at: timeline.date)
            let phase = PoseSolver.phase(at: elapsed)
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    YangpacaRealityView(
                        elapsed: elapsed,
                        restPose: restPose,
                        reduceMotion: reduceMotion,
                        tapDirection: controller.tapDirection,
                        tapElapsed: controller.tapElapsed(at: timeline.date)
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { value in
                            let width = max(proxy.size.width, 1.0)
                            let direction = Float((value.location.x / width) * 2.0 - 1.0)
                            controller.handleTap(horizontalDirection: direction, at: Date(), reduceMotion: reduceMotion)
                        }
                    )

                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: GreetingTiming.bottomControlIconSize, weight: .semibold))
                        .foregroundStyle(.black.opacity(GreetingTiming.bottomControlOpacity))
                        .frame(width: GreetingTiming.bottomControlWidth, height: GreetingTiming.bottomControlHeight)
                        .background(.ultraThinMaterial, in: Capsule())
                        .opacity(PoseSolver.uiOpacity(at: elapsed))
                        .padding(.bottom, GreetingTiming.bottomControlBottomPadding)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("양파카가 \(phase.accessibilityDescription)")
            .onChange(of: timeline.date) { _, date in
                controller.update(at: date, reduceMotion: reduceMotion)
            }
        }
    }
}

@available(iOS 18.0, *)
private struct YangpacaRealityView: View {
    let elapsed: TimeInterval
    let restPose: GreetingRestPose
    let reduceMotion: Bool
    let tapDirection: Float
    let tapElapsed: TimeInterval?

    private static let modelRootName = "YangpacaMotionRoot"
    private static let headMotionName = "YangpacaHeadMotion"
    private static let shadowName = "YangpacaShadow"

    var body: some View {
        RealityView { content in
            let modelRoot = Entity()
            modelRoot.name = Self.modelRootName
            content.add(modelRoot)

            content.add(Self.makeShadow())

            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = GreetingTiming.cameraFieldOfView
            camera.look(at: GreetingTiming.cameraTarget, from: GreetingTiming.cameraPosition, relativeTo: nil)
            content.add(camera)

            let light = DirectionalLight()
            light.light.intensity = GreetingTiming.directionalLightIntensity
            light.look(at: GreetingTiming.lightTarget, from: GreetingTiming.lightPosition, relativeTo: nil)
            content.add(light)

            // USDZ는 비동기로 불러오며, 실패하면 즉시 캡슐+구 형태의 양파카로 대체한다.
            let model: Entity
            if let url = Bundle.main.url(forResource: GreetingTiming.modelFileName, withExtension: GreetingTiming.modelFileExtension),
               let loaded = try? await Entity(contentsOf: url) {
                model = loaded
            } else {
                model = Self.makeFallbackYangpaca()
            }
            Self.prepareModel(model)
            modelRoot.addChild(model)
        } update: { content in
            let pose = PoseSolver.pose(at: elapsed, restPose: restPose, reduceMotion: reduceMotion, tapDirection: tapDirection, tapElapsed: tapElapsed)
            if let modelRoot = content.entities.first(where: { $0.name == Self.modelRootName }) {
                modelRoot.transform = Transform(scale: pose.scale, rotation: Self.rotationQuaternion(pose.rotation), translation: pose.position)
                if let headMotion = Self.findEntity(named: Self.headMotionName, in: modelRoot) {
                    headMotion.orientation = Self.rotationQuaternion(SIMD3<Float>(pose.headPitch, 0.0, pose.headRoll))
                }
            }
            if let shadow = content.entities.first(where: { $0.name == Self.shadowName }) {
                shadow.position = SIMD3<Float>(pose.position.x, GreetingTiming.shadowGroundY, pose.position.z + GreetingTiming.shadowZOffset)
                shadow.scale = SIMD3<Float>(pose.shadowScale.x, 1.0, pose.shadowScale.y)
                shadow.components.set(OpacityComponent(opacity: pose.shadowOpacity))
            }
        }
        .background(Color.white)
        .ignoresSafeArea()
    }

    @MainActor
    private static func makeShadow() -> ModelEntity {
        let mesh = MeshResource.generatePlane(width: GreetingTiming.shadowMeshSize, depth: GreetingTiming.shadowMeshSize, cornerRadius: GreetingTiming.shadowCornerRadius)
        let shadow = ModelEntity(mesh: mesh, materials: [SimpleMaterial(color: .black, roughness: 1.0, isMetallic: false)])
        shadow.name = shadowName
        shadow.components.set(OpacityComponent(opacity: GreetingTiming.shadowIdleOpacity))
        return shadow
    }

    @MainActor
    private static func makeFallbackYangpaca() -> Entity {
        let root = Entity()
        root.name = "FallbackYangpaca"
        let white = SimpleMaterial(color: .white, roughness: 0.92, isMetallic: false)
        let gray = SimpleMaterial(color: .lightGray, roughness: 0.95, isMetallic: false)
        let black = SimpleMaterial(color: .black, roughness: 1.0, isMetallic: false)
        let bodyMesh = MeshResource(shape: .generateCapsule(height: GreetingTiming.fallbackBodyHeight, radius: GreetingTiming.fallbackBodyRadius))
        let body = ModelEntity(mesh: bodyMesh, materials: [white])
        body.orientation = simd_quatf(angle: .pi / 2.0, axis: SIMD3<Float>(1.0, 0.0, 0.0))
        root.addChild(body)

        let head = Entity()
        head.name = "FallbackHead"
        head.position = GreetingTiming.fallbackHeadPosition
        root.addChild(head)
        head.addChild(ModelEntity(mesh: .generateSphere(radius: GreetingTiming.fallbackHeadRadius), materials: [gray]))

        for (name, position) in [("LeftEar", GreetingTiming.fallbackLeftEarPosition), ("RightEar", GreetingTiming.fallbackRightEarPosition)] {
            let ear = ModelEntity(mesh: .generateSphere(radius: GreetingTiming.fallbackEarRadius), materials: [white])
            ear.name = name
            ear.position = position
            ear.scale = GreetingTiming.fallbackEarScale
            head.addChild(ear)
        }
        for position in [GreetingTiming.fallbackLeftEyePosition, GreetingTiming.fallbackRightEyePosition] {
            let eye = ModelEntity(mesh: .generateSphere(radius: GreetingTiming.fallbackEyeRadius), materials: [black])
            eye.position = position
            head.addChild(eye)
        }
        return root
    }

    @MainActor
    private static func prepareModel(_ model: Entity) {
        installHeadMotionPivot(in: model)
        let bounds = model.visualBounds(relativeTo: model)
        let height = max(bounds.extents.y, Float.ulpOfOne)
        let scale = GreetingTiming.modelCanonicalHeight / height
        model.scale = SIMD3<Float>(repeating: scale)
        model.position = SIMD3<Float>(-bounds.center.x * scale, -bounds.min.y * scale, -bounds.center.z * scale)
    }

    @MainActor
    private static func installHeadMotionPivot(in model: Entity) {
        guard let head = findHeadCandidate(in: model), let parent = head.parent else { return }
        let authoredPivot = Entity()
        authoredPivot.transform = head.transform
        parent.addChild(authoredPivot)
        let motionPivot = Entity()
        motionPivot.name = headMotionName
        authoredPivot.addChild(motionPivot)
        head.removeFromParent()
        head.transform = .identity
        motionPivot.addChild(head)
    }

    @MainActor
    private static func findHeadCandidate(in entity: Entity) -> Entity? {
        let name = entity.name.lowercased()
        if name.contains("head") || name.contains("face") { return entity }
        for child in entity.children {
            if let match = findHeadCandidate(in: child) { return match }
        }
        return nil
    }

    @MainActor
    private static func findEntity(named name: String, in entity: Entity) -> Entity? {
        if entity.name == name { return entity }
        for child in entity.children {
            if let match = findEntity(named: name, in: child) { return match }
        }
        return nil
    }

    private static func rotationQuaternion(_ euler: SIMD3<Float>) -> simd_quatf {
        let x = simd_quatf(angle: euler.x, axis: SIMD3<Float>(1.0, 0.0, 0.0))
        let y = simd_quatf(angle: euler.y, axis: SIMD3<Float>(0.0, 1.0, 0.0))
        let z = simd_quatf(angle: euler.z, axis: SIMD3<Float>(0.0, 0.0, 1.0))
        return y * x * z
    }
}
