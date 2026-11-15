// EyeConfiguration.swift
// 각 감정의 눈 크기·색상·눈꺼풀·하이라이트 배치를 데이터로 정의합니다.
// 화면을 직접 그리는 대신 렌더러가 읽을 설정값을 제공합니다.
// 숫자는 디자인 좌표와 비율이므로 바꾸면 표정 모양도 달라집니다.

import CoreGraphics

nonisolated struct PupilVisualOverride: Equatable, Sendable {
    let ellipseFrame: CGRect
    let figmaBlurRadius: CGFloat
    var layerScale: CGFloat = 1
}

nonisolated enum EyeSide: Equatable, Sendable {
    case left
    case right
}

nonisolated enum EmotionOverlayRole: Equatable, Sendable {
    case positiveLower
    case positiveUpper
    case disappointed
    case angry
}

nonisolated enum FlattenedPathCommand: Equatable, Sendable {
    case move(CGPoint)
    case line(CGPoint)
    case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
    case close
}

nonisolated struct FlattenedEmotionOverlay: Equatable, Sendable {
    let eye: EyeSide
    let role: EmotionOverlayRole
    let commands: [FlattenedPathCommand]
}

nonisolated struct EyeConfiguration: Equatable, Sendable {
    var irisAssemblyScale: CGFloat
    let pupil: PupilVisualOverride
    let showsLargeHighlight: Bool
    let showsSmallHighlights: Bool
    let showsSparkles: Bool
    let showsHeartHighlights: Bool
    let irisAssemblyOffsets: [CGSize]
    var pupilOffsets: [CGSize] = [.zero, .zero]
    var pupilEllipseFrames: [CGRect]? = nil
    let overlays: [FlattenedEmotionOverlay]
    var largeHighlightOpacity: CGFloat? = nil
    var showsMemorySparkles = false
    var starHighlightOpacity: CGFloat = 0
    var dizzyOpacity: CGFloat = 0
    var heartHighlightOpacity: CGFloat = 0
    var heartHighlightFrame = CGRect(x: 72, y: 100, width: 152, height: 143)
    var sparkleOpacity: CGFloat = 1
    var lowerLidProgress: CGFloat = 0
    var upperLidProgress: CGFloat = 0
    var disappointedLidProgress: CGFloat = 0
    var angryLidProgress: CGFloat = 0

    // Shared mask geometry must not depend on one emotion's active overlays.
    nonisolated static var positiveLidOverlays: [FlattenedEmotionOverlay] { Source.positiveOverlays }
}

/// Shared stage geometry: centering moves eyes, lids and blink covers together.
nonisolated enum EyeGeometry {
    static let stageSize = CGSize(width: 1679, height: 704)
    static let scleraSize = CGSize(width: 578.203613, height: 564)
    static let scleraOrigins = [CGPoint(x: 108.001, y: 63), CGPoint(x: 916.999779, y: 63)]
    static let centeringOffset = CGSize(
        width: stageSize.width / 2 - (scleraOrigins[0].x + scleraOrigins[1].x + scleraSize.width) / 2,
        height: stageSize.height / 2 - (scleraOrigins[0].y + scleraSize.height / 2)
    )
}

extension Emotion {
    nonisolated var eyeConfiguration: EyeConfiguration {
        switch self {
        case .idle:
            .idle
        case .greeting:
            .greeting
        case .happy:
            .happy
        case .expectation:
            .expectation
        case .dizzy:
            .dizzy
        case .closedDownFast, .closedDownSlow, .closedUp:
            .idle
        case .surprised:
            .surprised
        case .questioned:
            .questioned
        case .disappointed:
            .disappointed
        case .angry:
            .angry
        }
    }
}

private extension EyeConfiguration {
    nonisolated static var happy: EyeConfiguration {
        positiveReaction
    }

    nonisolated static var greeting: EyeConfiguration {
        var result = positiveReaction.removingUpperPositiveLids()
        result.heartHighlightFrame.origin.x = 258
        return result
    }

    nonisolated static var expectation: EyeConfiguration {
        var result = idle.removingUpperPositiveLids()
        result.starHighlightOpacity = 1
        result.largeHighlightOpacity = 0
        return result
    }

    nonisolated static var dizzy: EyeConfiguration {
        var result = idle
        result.dizzyOpacity = 1
        result.largeHighlightOpacity = 0
        return result
    }

    nonisolated func removingUpperPositiveLids() -> EyeConfiguration {
        EyeConfiguration(
            irisAssemblyScale: irisAssemblyScale, pupil: pupil,
            showsLargeHighlight: showsLargeHighlight, showsSmallHighlights: showsSmallHighlights,
            showsSparkles: showsSparkles, showsHeartHighlights: showsHeartHighlights,
            irisAssemblyOffsets: irisAssemblyOffsets, pupilOffsets: pupilOffsets,
            pupilEllipseFrames: pupilEllipseFrames,
            overlays: Source.positiveOverlays.filter { $0.role == .positiveLower }
        )
    }

    nonisolated enum Source {
        nonisolated static let idlePupilFrameSize: CGFloat = 146.1575
        nonisolated static let finalPupilFrameSize: CGFloat = 329.183014
        nonisolated static let pupilScale = finalPupilFrameSize / idlePupilFrameSize

        nonisolated static let idlePupil = PupilVisualOverride(
            ellipseFrame: CGRect(
                x: -0.70703125,
                y: 8.4208984375,
                width: 310,
                height: 310
            ),
            figmaBlurRadius: 11.429965
        )

        // Every coordinate below is already flattened into the final 874×402
        // landscape validation canvas and re-anchored to the confirmed Final
        // BaseEye sclera bounds. No Figma hierarchy transform remains at runtime.
        nonisolated static let positiveOverlays = [
            FlattenedEmotionOverlay(
                eye: .left,
                role: .positiveLower,
                commands: [
                    .move(CGPoint(x: 46.934784239, y: 295.097187633)),
                    .curve(
                        to: CGPoint(x: 384.699362211, y: 321.218915249),
                        control1: CGPoint(x: 186.535529146, y: 239.172875220),
                        control2: CGPoint(x: 261.358762034, y: 233.281572289)
                    ),
                    .line(CGPoint(x: 374.419439668, y: 456.289577781)),
                    .line(CGPoint(x: 36.654861696, y: 430.167850165)),
                    .close
                ]
            ),
            FlattenedEmotionOverlay(
                eye: .right,
                role: .positiveLower,
                commands: [
                    .move(CGPoint(x: 786.172481754, y: 295.097187633)),
                    .curve(
                        to: CGPoint(x: 448.407903782, y: 321.218915249),
                        control1: CGPoint(x: 646.571736847, y: 239.172875220),
                        control2: CGPoint(x: 571.748503959, y: 233.281572289)
                    ),
                    .line(CGPoint(x: 458.687826324, y: 456.289577781)),
                    .line(CGPoint(x: 796.452404297, y: 430.167850165)),
                    .close
                ]
            ),
            FlattenedEmotionOverlay(
                eye: .left,
                role: .positiveUpper,
                commands: [
                    .move(CGPoint(x: 7.817100121, y: 11.741103170)),
                    .line(CGPoint(x: 317.266266920, y: -76.466240695)),
                    .curve(
                        to: CGPoint(x: 353.134284438, y: 109.227293233),
                        control1: CGPoint(x: 317.266266920, y: -76.466240695),
                        control2: CGPoint(x: 495.734268726, y: 200.083109045)
                    ),
                    .curve(
                        to: CGPoint(x: 46.437910492, y: 215.374455019),
                        control1: CGPoint(x: 210.534300149, y: 18.371477420),
                        control2: CGPoint(x: 101.655906993, y: 90.255517250)
                    ),
                    .curve(
                        to: CGPoint(x: 7.817100121, y: 11.741103170),
                        control1: CGPoint(x: -8.780086008, y: 340.493392788),
                        control2: CGPoint(x: 7.817100121, y: 11.741103170)
                    ),
                    .close
                ]
            ),
            FlattenedEmotionOverlay(
                eye: .right,
                role: .positiveUpper,
                commands: [
                    .move(CGPoint(x: 844.991415581, y: 11.741103170)),
                    .line(CGPoint(x: 535.542248782, y: -76.466240695)),
                    .curve(
                        to: CGPoint(x: 499.674231265, y: 109.227293233),
                        control1: CGPoint(x: 535.542248782, y: -76.466240695),
                        control2: CGPoint(x: 357.074246976, y: 200.083109045)
                    ),
                    .curve(
                        to: CGPoint(x: 806.370605210, y: 215.374455019),
                        control1: CGPoint(x: 642.274215553, y: 18.371477420),
                        control2: CGPoint(x: 751.152608710, y: 90.255517250)
                    ),
                    .curve(
                        to: CGPoint(x: 844.991415581, y: 11.741103170),
                        control1: CGPoint(x: 861.588601711, y: 340.493392788),
                        control2: CGPoint(x: 844.991415581, y: 11.741103170)
                    ),
                    .close
                ]
            )
        ]

        nonisolated static let disappointedOverlays = [
            FlattenedEmotionOverlay(
                eye: .left,
                role: .disappointed,
                commands: [
                    .move(CGPoint(x: -34.819175306, y: 45.519959168)),
                    .line(CGPoint(x: 261.191075087, y: -100.664425161)),
                    .line(CGPoint(x: 329.192844777, y: 100.815645775)),
                    .curve(
                        to: CGPoint(x: 37.148278611, y: 235.715317063),
                        control1: CGPoint(x: 199.628065912, y: 88.614081901),
                        control2: CGPoint(x: 120.214592620, y: 125.752616551)
                    ),
                    .line(CGPoint(x: -34.819175306, y: 45.519959168)),
                    .close
                ]
            ),
            FlattenedEmotionOverlay(
                eye: .right,
                role: .disappointed,
                commands: [
                    .move(CGPoint(x: 873.238328248, y: 45.519959168)),
                    .line(CGPoint(x: 577.228077855, y: -100.664425161)),
                    .line(CGPoint(x: 509.226308165, y: 100.815645775)),
                    .curve(
                        to: CGPoint(x: 801.270874331, y: 235.715317063),
                        control1: CGPoint(x: 638.791087029, y: 88.614081901),
                        control2: CGPoint(x: 718.204560321, y: 125.752616551)
                    ),
                    .line(CGPoint(x: 873.238328248, y: 45.519959168)),
                    .close
                ]
            )
        ]

        nonisolated static let angryOverlays = [
            FlattenedEmotionOverlay(
                eye: .left,
                role: .angry,
                commands: [
                    .move(CGPoint(x: 66.309336996, y: -38.809816995)),
                    .line(CGPoint(x: 436.527513951, y: 53.730448136)),
                    .line(CGPoint(x: 389.813224385, y: 240.616426419)),
                    .line(CGPoint(x: 19.595047430, y: 148.076155076)),
                    .close
                ]
            ),
            FlattenedEmotionOverlay(
                eye: .right,
                role: .angry,
                commands: [
                    .move(CGPoint(x: 786.778731004, y: -38.809816995)),
                    .line(CGPoint(x: 416.560554048, y: 53.730448136)),
                    .line(CGPoint(x: 463.274843614, y: 240.616426419)),
                    .line(CGPoint(x: 833.493020569, y: 148.076155076)),
                    .close
                ]
            )
        ]
    }

    nonisolated static let idle = EyeConfiguration(
        irisAssemblyScale: 1,
        pupil: Source.idlePupil,
        showsLargeHighlight: true,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: false,
        irisAssemblyOffsets: [.zero, .zero],
        overlays: []
    )

    nonisolated static let positiveReaction = EyeConfiguration(
        irisAssemblyScale: 219.723663 / 211.300446,
        pupil: PupilVisualOverride(
            ellipseFrame: CGRect(
                origin: .zero,
                size: CGSize(
                    width: Source.finalPupilFrameSize,
                    height: Source.finalPupilFrameSize
                )
            ),
            figmaBlurRadius: 5.27719593
        ),
        showsLargeHighlight: false,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: true,
        irisAssemblyOffsets: [.zero, .zero],
        overlays: Source.positiveOverlays
    )

    nonisolated static let surprised = EyeConfiguration(
        irisAssemblyScale: 1,
        pupil: PupilVisualOverride(
            ellipseFrame: Source.idlePupil.ellipseFrame,
            figmaBlurRadius: Source.idlePupil.figmaBlurRadius,
            layerScale: 0.9
        ),
        showsLargeHighlight: true,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: false,
        irisAssemblyOffsets: [.zero, .zero],
        pupilOffsets: [
            CGSize(
                width: (8.1796875 - 4.125) * Source.pupilScale,
                height: 0
            ),
            .zero
        ],
        overlays: []
    )

    nonisolated static let questioned = EyeConfiguration(
        irisAssemblyScale: 1,
        pupil: Source.idlePupil,
        showsLargeHighlight: true,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: false,
        irisAssemblyOffsets: [.zero, .zero],
        // Figma Group 30 maps to the first landscape eye; Group 29 maps to
        // the second. Apply only each leaf's delta from its matching Idle
        // pupil, then express that delta in the confirmed Final BaseEye scale.
        pupilEllipseFrames: [
            CGRect(
                x: Source.idlePupil.ellipseFrame.minX
                    + ((5.60546875 - 4.12504196) * Source.pupilScale),
                y: Source.idlePupil.ellipseFrame.minY
                    + ((5.55126953 - 8.62290668) * Source.pupilScale),
                width: Source.idlePupil.ellipseFrame.width
                    + ((140 - 137.64025879) * Source.pupilScale),
                height: Source.idlePupil.ellipseFrame.height
                    + ((140 - 137.64025879) * Source.pupilScale)
            ),
            CGRect(
                x: Source.idlePupil.ellipseFrame.minX
                    + ((2.607421875 + 0.31403589) * Source.pupilScale),
                y: Source.idlePupil.ellipseFrame.minY
                    + ((6.5517578125 - 3.73910761) * Source.pupilScale),
                width: Source.idlePupil.ellipseFrame.width
                    + ((141 - 137.64025879) * Source.pupilScale),
                height: Source.idlePupil.ellipseFrame.height
                    + ((140 - 137.64025879) * Source.pupilScale)
            )
        ],
        overlays: []
    )

    nonisolated static let disappointed = EyeConfiguration(
        irisAssemblyScale: 1,
        pupil: Source.idlePupil,
        showsLargeHighlight: true,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: false,
        irisAssemblyOffsets: [.zero, .zero],
        overlays: Source.disappointedOverlays
    )

    nonisolated static let angry = EyeConfiguration(
        irisAssemblyScale: 1,
        pupil: Source.idlePupil,
        showsLargeHighlight: false,
        showsSmallHighlights: true,
        showsSparkles: true,
        showsHeartHighlights: false,
        irisAssemblyOffsets: [
            CGSize(width: -15.36842105263158, height: 19.210526315789476),
            CGSize(width: 13.447368421052632, height: 19.210526315789476)
        ],
        overlays: Source.angryOverlays
    )
}
