// EyePose.swift
// 한 시점의 눈 표정을 표현하고 두 표정 사이를 보간합니다.
// 기본 감정에 경청·하이라이트·눈꺼풀 가중치를 합쳐 렌더러 설정을 만듭니다.
// 가중치와 좌표 수식은 최종 눈 모양을 결정합니다.

import CoreGraphics

/// A snapshot of geometry and eyelid weights, including an interrupted morph.
/// Fixed overlay identities let old lids withdraw as new lids enter.
nonisolated struct EyePose: Equatable {
    var configuration: EyeConfiguration
    var positive: CGFloat
    var positiveUpper: CGFloat
    var disappointed: CGFloat
    var angry: CGFloat
    var hearts: CGFloat
    var largeHighlight: CGFloat
    var closed: CGFloat
    var closedUp: CGFloat

    init(emotion: Emotion) {
        configuration = emotion.eyeConfiguration
        positive = emotion == .happy || emotion == .greeting || emotion == .expectation ? 1 : 0
        positiveUpper = emotion == .happy ? 1 : 0
        disappointed = emotion == .disappointed ? 1 : 0
        angry = emotion == .angry ? 1 : 0
        hearts = configuration.showsHeartHighlights ? 1 : 0
        largeHighlight = configuration.largeHighlightOpacity ?? (configuration.showsLargeHighlight ? 1 : 0)
        closed = emotion.isClosedExpression ? 1 : 0
        closedUp = emotion == .closedUp ? 1 : 0
    }

    /// One rendering contract for all iris-attached highlights and eyelids.
    func renderConfiguration(attention: CGFloat = 0, acknowledgement: CGFloat = 0,
                             listeningIntent: ListeningIntent? = nil, listeningWeight: CGFloat = 0,
                             listeningEmotion: Emotion? = nil, listeningSourcePose: EyePose? = nil,
                             listeningTransitionProgress: CGFloat = 1) -> EyeConfiguration {
        if let listeningEmotion {
            let target = EyePose(emotion: listeningEmotion)
            let listeningPose = listeningSourcePose?.interpolated(to: target, progress: listeningTransitionProgress) ?? target
            return interpolated(to: listeningPose,
                                progress: min(max(listeningWeight, 0), 1))
                .renderConfiguration(attention: attention, acknowledgement: acknowledgement)
        }
        var result = configuration
        result.irisAssemblyScale *= 1 + 0.015 * attention + 0.06 * acknowledgement
        result.largeHighlightOpacity = largeHighlight
        result.heartHighlightOpacity = hearts
        result.sparkleOpacity = 1 - max(angry, result.dizzyOpacity)
        result.lowerLidProgress = (positive + 0.17 * positiveUpper) * (1 + 0.4 * acknowledgement)
        result.upperLidProgress = 1.05 * positiveUpper * (1 + 0.4 * acknowledgement)
        result.disappointedLidProgress = disappointed
        result.angryLidProgress = angry
        let weight = min(max(listeningWeight, 0), 0.5)
        switch listeningIntent {
        case .celebrate:
            result.lowerLidProgress += 0.7 * weight
            result.upperLidProgress += 0.25 * weight
        case .concern:
            result.disappointedLidProgress = max(result.disappointedLidProgress, 0.65 * weight)
        case .surprise:
            result.irisAssemblyScale *= 1 + 0.12 * weight
        default: break
        }
        return result
    }

    func interpolated(to target: Self, progress: CGFloat) -> Self {
        let p = min(max(progress, 0), 1)
        if p == 0 { return self }
        if p == 1 { return target }
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * p }
        func size(_ a: CGSize, _ b: CGSize) -> CGSize {
            CGSize(width: mix(a.width, b.width), height: mix(a.height, b.height))
        }
        func rect(_ a: CGRect, _ b: CGRect) -> CGRect {
            CGRect(x: mix(a.minX, b.minX), y: mix(a.minY, b.minY),
                   width: mix(a.width, b.width), height: mix(a.height, b.height))
        }
        let a = configuration
        let b = target.configuration
        let aFrames = a.pupilEllipseFrames ?? Array(repeating: a.pupil.ellipseFrame, count: 2)
        let bFrames = b.pupilEllipseFrames ?? Array(repeating: b.pupil.ellipseFrame, count: 2)
        var result = target
        result.configuration = EyeConfiguration(
            irisAssemblyScale: mix(a.irisAssemblyScale, b.irisAssemblyScale),
            pupil: PupilVisualOverride(
                ellipseFrame: rect(a.pupil.ellipseFrame, b.pupil.ellipseFrame),
                figmaBlurRadius: mix(a.pupil.figmaBlurRadius, b.pupil.figmaBlurRadius),
                layerScale: mix(a.pupil.layerScale, b.pupil.layerScale)
            ),
            showsLargeHighlight: true,
            showsSmallHighlights: b.showsSmallHighlights,
            showsSparkles: b.showsSparkles,
            showsHeartHighlights: true,
            irisAssemblyOffsets: zip(a.irisAssemblyOffsets, b.irisAssemblyOffsets).map(size),
            pupilOffsets: zip(a.pupilOffsets, b.pupilOffsets).map(size),
            pupilEllipseFrames: zip(aFrames, bFrames).map(rect),
            overlays: []
        )
        result.positive = mix(positive, target.positive)
        result.positiveUpper = mix(positiveUpper, target.positiveUpper)
        result.disappointed = mix(disappointed, target.disappointed)
        result.angry = mix(angry, target.angry)
        result.hearts = mix(hearts, target.hearts)
        result.largeHighlight = mix(largeHighlight, target.largeHighlight)
        result.closed = mix(closed, target.closed)
        result.closedUp = mix(closedUp, target.closedUp)
        result.configuration.starHighlightOpacity = mix(a.starHighlightOpacity, b.starHighlightOpacity)
        result.configuration.heartHighlightFrame = rect(a.heartHighlightFrame, b.heartHighlightFrame)
        result.configuration.dizzyOpacity = mix(a.dizzyOpacity, b.dizzyOpacity)
        return result
    }
}
