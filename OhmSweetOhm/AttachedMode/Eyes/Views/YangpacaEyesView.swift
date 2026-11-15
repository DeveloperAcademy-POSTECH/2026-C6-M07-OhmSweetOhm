// YangpacaEyesView.swift
// 표정 관리자가 공개한 값으로 눈·눈동자·눈꺼풀·하이라이트를 그립니다.
// 이 파일은 렌더링을 담당하며 마이크나 카메라의 시작/중단을 소유하지 않습니다.
// 표정 전환·시선·경청 가중치가 함께 적용됩니다. 디자인 좌표·레이어 순서·보간 수식을 바꾸면 모양이 달라집니다.
// OSO_LEGACY_PORTRAIT_EYES 조건부 코드는 현재 기본 빌드에서 제외됩니다.

import SwiftUI

struct YangpacaEyesView: View, Animatable {
    private enum Layout {
        static let landscapeDesignSize = CGSize(width: 874, height: 402)
        static let finalStageSize = EyeGeometry.stageSize
    }

    let emotion: Emotion
    var sourcePose: EyePose? = nil
    var attentionWeight: CGFloat = 0
    var acknowledgementProgress: CGFloat = 0
    var speechIrisScale: CGFloat = 1
    var gazeLockWeight: CGFloat = 0
    var listeningGazeWeight: CGFloat = 0
    var listeningGazeTime: TimeInterval = 0
    var tracksPerson = false
    var showsCarrotGuide = false
    var showsMemorySparkles = false
    var cameraReflectionFrame: CGImage? = nil
    var photoPreviewActive = false
    var photoBlinkProgress: CGFloat = 0
    var listeningIntent: ListeningIntent? = nil
    var listeningEmotion: Emotion? = nil
    var listeningSourcePose: EyePose? = nil
    var listeningTransitionProgress: CGFloat = 1
    var listeningWeight: CGFloat = 0
    var winkProgress: CGFloat = 0

    typealias EyeAnimation = AnimatablePair<AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>, CGFloat>
    typealias ExistingAnimation = AnimatablePair<EyeAnimation, AnimatablePair<CGFloat, CGFloat>>
    var animatableData: AnimatablePair<ExistingAnimation, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(ExistingAnimation(EyeAnimation(AnimatablePair(AnimatablePair(transitionProgress, attentionWeight),
                             AnimatablePair(acknowledgementProgress, gazeLockWeight)), listeningWeight),
                             AnimatablePair(listeningTransitionProgress, winkProgress)), AnimatablePair(listeningGazeWeight, speechIrisScale)) }
        set {
            let data = newValue.first.first
            transitionProgress = data.first.first.first
            attentionWeight = data.first.first.second
            acknowledgementProgress = data.first.second.first
            gazeLockWeight = data.first.second.second
            listeningWeight = data.second
            listeningTransitionProgress = newValue.first.second.first
            winkProgress = newValue.first.second.second
            listeningGazeWeight = newValue.second.first
            speechIrisScale = newValue.second.second
        }
    }
    var transitionProgress: CGFloat = 1
    var blinkProgress: CGFloat = 0
    var blinkPresentationPhase: BlinkPresentationPhase = .transition
    var tensionOffsetX: CGFloat = 0
    var gazeOffset: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let stageScale = min(
                proxy.size.width / Layout.finalStageSize.width,
                proxy.size.height / Layout.finalStageSize.height
            )
            let canvasScale = min(
                proxy.size.width / Layout.landscapeDesignSize.width,
                proxy.size.height / Layout.landscapeDesignSize.height
            )
            let progress = min(max(transitionProgress, 0), 1)
            let pose = photoPreviewActive
                ? EyePose(emotion: .idle)
                : (sourcePose ?? EyePose(emotion: .idle)).interpolated(
                    to: EyePose(emotion: emotion), progress: progress
                )
            let configuration: EyeConfiguration = {
                let isPhotoPreview = photoPreviewActive
                var configuration = pose.renderConfiguration(attention: isPhotoPreview ? 0 : attentionWeight,
                                                         acknowledgement: isPhotoPreview ? 0 : acknowledgementProgress,
                                                         listeningIntent: isPhotoPreview ? nil : listeningIntent,
                                                         listeningWeight: isPhotoPreview ? 0 : listeningWeight,
                                                         listeningEmotion: isPhotoPreview ? nil : listeningEmotion,
                                                         listeningSourcePose: isPhotoPreview ? nil : listeningSourcePose,
                                                         listeningTransitionProgress: isPhotoPreview ? 1 : listeningTransitionProgress)
                configuration.showsMemorySparkles = showsMemorySparkles
                configuration.irisAssemblyScale *= isPhotoPreview ? 1 : speechIrisScale
                return configuration
            }()
            let gazeAttention = tracksPerson ? gazeLockWeight : max(attentionWeight, gazeLockWeight)
            let attendedGaze = ListeningGaze.offset(
                from: gazeOffset, attention: gazeAttention, listening: listeningGazeWeight,
                at: listeningGazeTime, tracksPerson: tracksPerson
            )
            let listeningAperture = listeningEmotion == .surprised || listeningIntent == .surprise
                ? max(0, 1 - 2 * listeningWeight) : 1
            let effectiveBlink = photoPreviewActive
                ? photoBlinkProgress : max(blinkProgress, 0.17 * attentionWeight * listeningAperture)
            let effectiveWink = photoPreviewActive ? 0 : winkProgress

            ZStack {
                Group {
                    FinalEyesStage(
                        configuration: configuration,
                        transitionProgress: progress,
                        blinkProgresses: [max(effectiveBlink, effectiveWink), effectiveBlink],
                        blinkPresentationPhase: blinkPresentationPhase,
                        gazeOffset: attendedGaze,
                        renderScale: stageScale,
                        showsCarrotGuide: showsCarrotGuide,
                        cameraReflectionFrame: cameraReflectionFrame
                    )
                    .frame(
                        width: Layout.finalStageSize.width,
                        height: Layout.finalStageSize.height
                    )
                    .scaleEffect(stageScale)


                }
                .opacity(1 - pose.closed)

                ClosedExpressionStage(upProgress: pose.closedUp)
                    .frame(width: Layout.finalStageSize.width, height: Layout.finalStageSize.height)
                    .scaleEffect(stageScale)
                    .opacity(pose.closed)

                StageBlinkCoverView(progress: effectiveBlink, phase: blinkPresentationPhase, winkProgress: effectiveWink)
                    .frame(width: Layout.finalStageSize.width, height: Layout.finalStageSize.height)
                    .scaleEffect(stageScale)

            }
            .offset(x: tensionOffsetX * canvasScale + EyeGeometry.centeringOffset.width * stageScale,
                    y: EyeGeometry.centeringOffset.height * stageScale)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(
            Layout.landscapeDesignSize.width / Layout.landscapeDesignSize.height,
            contentMode: .fit
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("양파카 눈")
        .accessibilityValue(emotion.accessibilityName)
    }


}

struct AnimatedEyesView: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @ObservedObject var presentationController: EmotionPresentationController
    var gazeOffset: CGSize = .zero
    var tracksPerson = false
    var showsCarrotGuide = false
    var showsMemorySparkles = false
    var cameraReflectionFrame: CGImage? = nil
    var photoPreviewActive = false
    var photoBlinkProgress: CGFloat = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1,
                                paused: accessibilityReduceMotion || presentationController.listeningGazeWeight == 0)) { context in
            if photoPreviewActive {
                // Use a fresh neutral eye view so an in-flight wake/blink animation
                // cannot carry a closed pose into the camera countdown.
                YangpacaEyesView(
                    emotion: .idle,
                    tracksPerson: tracksPerson,
                    cameraReflectionFrame: cameraReflectionFrame,
                    photoPreviewActive: true,
                    photoBlinkProgress: photoBlinkProgress,
                    transitionProgress: 1,
                    blinkProgress: photoBlinkProgress,
                    blinkPresentationPhase: .transition,
                    gazeOffset: gazeOffset
                )
            } else {
            YangpacaEyesView(
                emotion: presentationController.displayedEmotion,
                sourcePose: presentationController.sourcePose,
                attentionWeight: presentationController.attentionWeight,
                acknowledgementProgress: presentationController.isAcknowledging ? presentationController.socialBlinkProgress : 0,
                speechIrisScale: accessibilityReduceMotion ? 1 : presentationController.speechIrisScale,
                gazeLockWeight: presentationController.gazeLockWeight,
                listeningGazeWeight: presentationController.isReacting ? 0 : presentationController.listeningGazeWeight,
                listeningGazeTime: accessibilityReduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate,
                tracksPerson: tracksPerson,
                showsCarrotGuide: showsCarrotGuide,
                showsMemorySparkles: showsMemorySparkles,
                cameraReflectionFrame: cameraReflectionFrame,
                photoPreviewActive: photoPreviewActive,
                photoBlinkProgress: photoBlinkProgress,
                listeningIntent: presentationController.listeningIntent,
                listeningEmotion: presentationController.listeningEmotion,
                listeningSourcePose: presentationController.listeningSourcePose,
                listeningTransitionProgress: presentationController.listeningTransitionProgress,
                listeningWeight: presentationController.listeningReactionWeight,
                winkProgress: presentationController.winkProgress,
                transitionProgress: presentationController.transitionProgress,
                blinkProgress: max(photoBlinkProgress, presentationController.blinkProgress, presentationController.socialBlinkProgress),
                blinkPresentationPhase: photoBlinkProgress > 0 ? .transition : presentationController.blinkPresentationPhase,
                tensionOffsetX: presentationController.tensionOffsetX,
                gazeOffset: gazeOffset
            )
            }
        }
        .offset(y: presentationController.listeningNodOffset)
        .onChange(of: accessibilityReduceMotion) { _, reducesMotion in
            presentationController.setReducesMotion(reducesMotion)
        }
    }
}

private struct FinalEyesStage: View {
    fileprivate enum Layout {
        static let stageSize = EyeGeometry.stageSize
        static let finalScleraSize = EyeGeometry.scleraSize
        static let finalIrisGroupSize = CGSize(width: 475.90381, height: 468.46753)

        // Group 28/27 are the placement anchors. The mirrored left sclera's raw
        // Figma x is intentionally not treated as an axis-aligned frame origin.
        static let placements = [
            FinalEyePlacement(
                eye: .left,
                irisGroupOrigin: CGPoint(x: 204.001, y: 88),
                scleraScaleX: -1,
                irisAssemblyOrigin: CGPoint(x: 96, y: 25)
            ),
            FinalEyePlacement(
                eye: .right,
                irisGroupOrigin: CGPoint(x: 925.001, y: 88),
                scleraScaleX: 1,
                irisAssemblyOrigin: CGPoint(x: 8.001221, y: 25)
            )
        ]

        static func assertIrisParity(renderScale: CGFloat) {
            guard renderScale.isFinite, renderScale > 0 else { return }

            let renderedSizes = placements.map { _ in
                CGSize(
                    width: finalIrisGroupSize.width * renderScale,
                    height: finalIrisGroupSize.height * renderScale
                )
            }
            let scaleXs = placements.map { _ in renderScale }
            let scaleYs = placements.map { _ in renderScale }

            assert(renderedSizes.count == 2)
            assert(renderedSizes[0] == renderedSizes[1])
            assert(scaleXs[0] == scaleXs[1])
            assert(scaleYs[0] == scaleYs[1])
            assert(scaleXs[0] == scaleYs[0])
            assert(placements[1].irisGroupOrigin.x - placements[0].irisGroupOrigin.x == 721)
            assert(placements[0].irisGroupOrigin.y == placements[1].irisGroupOrigin.y)
            assert(placements[0].scleraScaleX == -1)
            assert(placements[1].scleraScaleX == 1)
        }
    }

    fileprivate struct FinalEyePlacement {
        let eye: EyeSide
        let irisGroupOrigin: CGPoint
        let scleraScaleX: CGFloat
        let irisAssemblyOrigin: CGPoint

        var scleraOrigin: CGPoint {
            CGPoint(
                x: irisGroupOrigin.x - irisAssemblyOrigin.x,
                y: irisGroupOrigin.y - irisAssemblyOrigin.y
            )
        }
    }

    let configuration: EyeConfiguration
    let transitionProgress: CGFloat
    let blinkProgresses: [CGFloat]
    let blinkPresentationPhase: BlinkPresentationPhase
    let gazeOffset: CGSize
    let showsCarrotGuide: Bool
    let cameraReflectionFrame: CGImage?

    init(
        configuration: EyeConfiguration,
        transitionProgress: CGFloat,
        blinkProgresses: [CGFloat],
        blinkPresentationPhase: BlinkPresentationPhase,
        gazeOffset: CGSize = .zero,
        renderScale: CGFloat,
        showsCarrotGuide: Bool = false,
        cameraReflectionFrame: CGImage? = nil
    ) {
        self.configuration = configuration
        self.transitionProgress = transitionProgress
        self.blinkProgresses = blinkProgresses
        self.blinkPresentationPhase = blinkPresentationPhase
        self.gazeOffset = gazeOffset
        self.showsCarrotGuide = showsCarrotGuide
        self.cameraReflectionFrame = cameraReflectionFrame

        #if DEBUG
        assert(configuration.irisAssemblyOffsets.count == Layout.placements.count)
        assert(blinkProgresses.count == Layout.placements.count)
        if let pupilEllipseFrames = configuration.pupilEllipseFrames {
            assert(pupilEllipseFrames.count == Layout.placements.count)
        }
        Layout.assertIrisParity(renderScale: renderScale)
        #endif
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Layout.placements.indices, id: \.self) { index in
                let placement = Layout.placements[index]
                let irisOffset = configuration.irisAssemblyOffsets[index]

                FinalEyeCompositionView(
                    eye: placement.eye,
                    configuration: configuration,
                    transitionProgress: transitionProgress,
                    blinkProgress: blinkProgresses[index],
                    blinkPresentationPhase: blinkPresentationPhase,
                    scleraScaleX: placement.scleraScaleX,
                    pupilOffset: configuration.pupilOffsets[index],
                    pupilEllipseFrame: configuration.pupilEllipseFrames?[index]
                        ?? configuration.pupil.ellipseFrame,
                    irisAssemblyOrigin: CGPoint(
                        x: placement.irisAssemblyOrigin.x + irisOffset.width + gazeOffset.width,
                        y: placement.irisAssemblyOrigin.y + irisOffset.height + gazeOffset.height
                    ),
                    irisAssemblySize: Layout.finalIrisGroupSize,
                    gazeOffset: gazeOffset,
                    showsCarrotGuide: showsCarrotGuide,
                    cameraReflectionFrame: cameraReflectionFrame
                )
                .frame(
                    width: Layout.finalScleraSize.width,
                    height: Layout.finalScleraSize.height
                )
                .position(
                    x: placement.scleraOrigin.x + (Layout.finalScleraSize.width / 2),
                    y: placement.scleraOrigin.y + (Layout.finalScleraSize.height / 2)
                )
            }
        }
        .frame(width: Layout.stageSize.width, height: Layout.stageSize.height)
    }
}

private struct FinalEyeCompositionView: View {
    private static let scleraSize = CGSize(width: 578.203613, height: 564)

    let eye: EyeSide
    let configuration: EyeConfiguration
    let transitionProgress: CGFloat
    let blinkProgress: CGFloat
    let blinkPresentationPhase: BlinkPresentationPhase
    let scleraScaleX: CGFloat
    let pupilOffset: CGSize
    let pupilEllipseFrame: CGRect
    let irisAssemblyOrigin: CGPoint
    let irisAssemblySize: CGSize
    var gazeOffset: CGSize = .zero
    var showsCarrotGuide = false
    var cameraReflectionFrame: CGImage? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            FinalScleraView(effectScale: 1)
                .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
                .scaleEffect(x: scleraScaleX, y: 1, anchor: .center)
                .position(x: Self.scleraSize.width / 2, y: Self.scleraSize.height / 2)

            CanonicalIrisAssemblyView(
                configuration: configuration,
                transitionProgress: transitionProgress,
                pupilOffset: pupilOffset,
                pupilEllipseFrame: pupilEllipseFrame,
                cameraReflectionFrame: cameraReflectionFrame
            )
            .frame(width: irisAssemblySize.width, height: irisAssemblySize.height)
            .overlay {
                if showsCarrotGuide {
                    Image("SnackCarrot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: irisAssemblySize.width * 0.75, height: irisAssemblySize.height * 0.75)
                        .opacity(0.5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(
                x: configuration.irisAssemblyScale * (1 - 0.14 * pow(min(abs(gazeOffset.width) / 160, 1), 2)),
                y: configuration.irisAssemblyScale * (1 - 0.08 * pow(min(abs(gazeOffset.height) / 100, 1), 2)),
                anchor: .center
            )
            .position(
                x: irisAssemblyOrigin.x + (irisAssemblySize.width / 2),
                y: irisAssemblyOrigin.y + (irisAssemblySize.height / 2)
            )


        }
        .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
        .compositingGroup()
        .mask {
            EyeApertureMask(eye: eye, configuration: configuration)
        }
    }
}

private struct FinalScleraView: View {
    let effectScale: CGFloat

    var body: some View {
        FinalScleraShape()
            .fill(
                Color.white
                    .shadow(
                        .inner(
                            color: .black.opacity(0.25),
                            radius: 22.5 * effectScale,
                            x: 0,
                            y: 12 * effectScale
                        )
                    )
                    .shadow(
                        .inner(
                            color: .black.opacity(0.25),
                            radius: 18.150001525878906 * effectScale,
                            x: 15 * effectScale,
                            y: -18 * effectScale
                        )
                    )
            )
    }
}

private struct FigmaGradientTransform {
    let m00: CGFloat
    let m01: CGFloat
    let m02: CGFloat
    let m10: CGFloat
    let m11: CGFloat
    let m12: CGFloat

    var vector: GradientVector {
        GradientVector(
            start: inverseTransform(x: 0, y: 0.5),
            end: inverseTransform(x: 1, y: 0.5)
        )
    }

    private func inverseTransform(x: CGFloat, y: CGFloat) -> UnitPoint {
        let determinant = (m00 * m11) - (m10 * m01)
        let translatedX = x - m02
        let translatedY = y - m12

        return UnitPoint(
            x: ((m11 * translatedX) - (m01 * translatedY)) / determinant,
            y: ((-m10 * translatedX) + (m00 * translatedY)) / determinant
        )
    }
}

private struct GradientVector {
    let start: UnitPoint
    let end: UnitPoint
}

private struct FigmaCircleInnerShadow: View {
    let color: Color
    let radius: CGFloat
    let spread: CGFloat

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let outerPath = Path(ellipseIn: bounds)
            let clearCorePath = Path(
                ellipseIn: bounds.insetBy(dx: spread, dy: spread)
            )

            context.drawLayer { shadowContext in
                shadowContext.clip(to: outerPath)
                shadowContext.fill(outerPath, with: .color(color))
                shadowContext.blendMode = .destinationOut
                shadowContext.addFilter(.blur(radius: radius))
                shadowContext.fill(clearCorePath, with: .color(.white))
            }
        }
    }
}

private struct CanonicalIrisAssemblyView: View {
    private enum Layout {
        static let assemblySize = CGSize(width: 475.9038, height: 468.4675)
        static let irisBase = CGRect(
            x: 2.125244140625,
            y: 0,
            width: 466.343,
            height: 466.343
        )
        static let irisTexture = CGRect(
            x: 9.560791015625,
            y: 2.125,
            width: 466.342529,
            height: 466.342529
        )
        static let pupil = CGRect(
            x: 70.705322265625,
            y: 68.5791015625,
            width: 329.183,
            height: 329.183
        )
        static let goldenReflection = irisBase
        static let largeHighlight = CGRect(
            x: 258.156494140625,
            y: 77.7236328125,
            width: 141.73155212,
            height: 141.73155212
        )
        static let smallHighlights = CGRect(
            x: 102.709228515625,
            y: 22.859375,
            width: 323.560,
            height: 365.759
        )
        static let sparkles = CGRect(
            x: 52.416259765625,
            y: 132.5869140625,
            width: 342.899,
            height: 260.603
        )
    }

    private enum ColorToken {
        static let irisTop = Color(red: 73 / 255, green: 38 / 255, blue: 18 / 255)
        static let irisBottom = Color(red: 210 / 255, green: 130 / 255, blue: 43 / 255)
        static let goldenReflection = Color(red: 1, green: 190 / 255, blue: 99 / 255)
        static let topShadow = Color(red: 28 / 255, green: 18 / 255, blue: 3 / 255)
        static let highlight = Color(red: 1, green: 241 / 255, blue: 230 / 255)
    }

    private enum GradientTransform {
        static let irisBase = FigmaGradientTransform(
            m00: 0, m01: 1, m02: 0,
            m10: -1, m11: 0, m12: 1
        )
        static let goldenReflection = FigmaGradientTransform(
            m00: -0.921240, m01: 1.942501, m02: -0.594151,
            m10: -1.942501, m11: -0.921240, m12: 2.155762
        )
    }

    let configuration: EyeConfiguration
    let transitionProgress: CGFloat
    let pupilOffset: CGSize
    let pupilEllipseFrame: CGRect
    var cameraReflectionFrame: CGImage? = nil

    var body: some View {
        let irisVector = GradientTransform.irisBase.vector
        let goldenReflectionVector = GradientTransform.goldenReflection.vector

        ZStack(alignment: .topLeading) {
            // 0. Iris Base
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: ColorToken.irisTop, location: 0.09904),
                                .init(color: ColorToken.irisBottom, location: 1)
                            ],
                            startPoint: irisVector.start,
                            endPoint: irisVector.end
                        )
                    )

                FigmaCircleInnerShadow(
                    color: .black.opacity(0.25),
                    radius: 17.373546600341797,
                    spread: 22.85993003845215
                )
            }
                .canonicalFrame(Layout.irisBase)

            // 1. Iris Texture
            FlattenedIrisTextureView()
                .canonicalFrame(Layout.irisTexture)
                .opacity(1 - 0.85 * configuration.dizzyOpacity)

            // 2. Pupil
            FinalPupilView(
                ellipseFrame: pupilEllipseFrame
            )
                .canonicalFrame(Layout.pupil)
                .scaleEffect(configuration.pupil.layerScale, anchor: .center)
                .opacity(1 - configuration.dizzyOpacity)
                .offset(pupilOffset)
                .blur(
                    radius: FigmaLayerBlur.radius(
                        figmaRadius: configuration.pupil.figmaBlurRadius
                    )
                )

            if let cameraReflectionFrame {
                Image(decorative: cameraReflectionFrame, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 250, height: 250)
                    .clipShape(Circle())
                    .opacity(0.7)
                    .position(x: Layout.pupil.midX + pupilOffset.width,
                              y: Layout.pupil.midY + pupilOffset.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // Upper shading stays attached to the iris, with the same light
            // direction in both eyes. The Figma matrix already encoded rotation.
            Circle()
                .fill(LinearGradient(stops: [
                    .init(color: ColorToken.topShadow.opacity(0.72), location: 0),
                    .init(color: ColorToken.topShadow.opacity(0.28), location: 0.30),
                    .init(color: .clear, location: 0.65)
                ], startPoint: .top, endPoint: .bottom))
                .canonicalFrame(Layout.irisBase)

            // 4. Golden Reflection
            Circle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(
                                color: Color(red: 150 / 255, green: 92 / 255, blue: 34 / 255).opacity(0),
                                location: 0.320413
                            ),
                            .init(color: ColorToken.goldenReflection, location: 1)
                        ],
                        startPoint: goldenReflectionVector.start,
                        endPoint: goldenReflectionVector.end
                    )
                )
                .canonicalFrame(Layout.goldenReflection)

            if configuration.showsMemorySparkles {
                // Cream four-point stars sit inside both irises during the first keepsake prompt.
                SparkleShape()
                    .fill(Color(red: 1, green: 232 / 255, blue: 198 / 255))
                    .canonicalFrame(CGRect(x: 60, y: 20, width: 350, height: 420))
            } else {
                // 5. Large Highlight: continuous even when the morph is interrupted.
                Circle()
                    .fill(Color(red: 1, green: 0.94523984, blue: 0.90074742))
                    .canonicalFrame(Layout.largeHighlight)
                    .blur(radius: FigmaLayerBlur.radius(figmaRadius: 8.686773300170898))
                    .opacity((configuration.largeHighlightOpacity ?? (configuration.showsLargeHighlight ? 1 : 0))
                             * (1 - configuration.dizzyOpacity))

                SparkleShape()
                    .fill(.white)
                    .canonicalFrame(Layout.largeHighlight.insetBy(dx: -12, dy: -12))
                    .opacity(configuration.starHighlightOpacity * (1 - configuration.dizzyOpacity))

            }

            // 6. Small Highlights
            if configuration.showsSmallHighlights {
                FinalSmallHighlightsView()
                    .canonicalFrame(Layout.smallHighlights)
                    .opacity(1 - configuration.dizzyOpacity)
            }

            // 7. Sparkles
            if configuration.showsSparkles || transitionProgress <= 0 {
                FinalSparklesView()
                    .canonicalFrame(Layout.sparkles)
                    .opacity(configuration.sparkleOpacity)
            } else if transitionProgress < 1 {
                FinalSparklesView()
                    .canonicalFrame(Layout.sparkles)
                    .opacity((1 - transitionProgress) * configuration.sparkleOpacity)
            }

            // Hearts share the iris' scale, gaze, perspective and aperture.
            HeartHighlightShape()
                .fill(Color(red: 1, green: 0.96499, blue: 0.93436))
                .canonicalFrame(configuration.heartHighlightFrame)
                .opacity(configuration.heartHighlightOpacity * (1 - configuration.dizzyOpacity))
            HeartHighlightShape()
                .fill(Color(red: 1, green: 0.92222, blue: 0.85415))
                .canonicalFrame(CGRect(x: 344, y: 380, width: 40, height: 36))
                .opacity(configuration.heartHighlightOpacity * (1 - configuration.dizzyOpacity))

            DizzySpiralView(visibility: configuration.dizzyOpacity)
                .canonicalFrame(Layout.irisBase.insetBy(dx: 35, dy: 35))

        }
        .frame(width: Layout.assemblySize.width, height: Layout.assemblySize.height)
    }
}

// Kept outside the production target while the old portrait renderer is being
// removed from historical validation snapshots.
#if DEBUG && OSO_LEGACY_PORTRAIT_EYES
private struct EyesCanvasView: View {
    let configuration: EyeConfiguration
    let blinkProgress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(configuration.eyes.indices, id: \.self) { index in
                SingleEyeView(
                    eye: index == 0 ? .left : .right,
                    placement: configuration.eyes[index],
                    configuration: configuration,
                    blinkProgress: blinkProgress
                )
            }

            EmotionEyelidView(
                placements: configuration.eyelids,
                scleraFrames: configuration.eyes.map(\.sclera)
            )
        }
    }
}

private struct SingleEyeView: View {
    let eye: EyeSide
    let placement: EyePlacement
    let configuration: EyeConfiguration
    let blinkProgress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScleraShape()
                .fill(.white)
                .figmaFrame(placement.sclera)

            IrisAssemblyView(configuration: configuration)
                .figmaFrame(placement.irisAssembly)

            BlinkOverlay(
                eye: eye,
                progress: blinkProgress,
                phase: .generalClosing
            )
                .figmaFrame(placement.sclera)
        }
        .mask {
            ScleraShape()
                .fill(.white)
                .figmaFrame(placement.sclera)
        }
    }
}

private struct IrisAssemblyView: View {
    private enum ColorToken {
        static let irisTop = Color(red: 73 / 255, green: 38 / 255, blue: 18 / 255)
        static let irisBottom = Color(red: 210 / 255, green: 130 / 255, blue: 43 / 255)
        static let ray = Color(red: 1, green: 204 / 255, blue: 135 / 255)
        static let pupilInner = Color(red: 39 / 255, green: 29 / 255, blue: 30 / 255)
        static let pupilOuter = Color(red: 65 / 255, green: 27 / 255, blue: 16 / 255)
        static let goldenReflection = Color(red: 1, green: 190 / 255, blue: 99 / 255)
        static let topShadow = Color(red: 28 / 255, green: 18 / 255, blue: 3 / 255)
        static let largeHighlight = Color(red: 1, green: 241 / 255, blue: 230 / 255)
        static let sparkle = Color(red: 1, green: 232 / 255, blue: 198 / 255)
    }

    let configuration: EyeConfiguration

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 211.30, proxy.size.height / 208)
            let irisSize = configuration.irisDiameter

            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: ColorToken.irisTop, location: 0.09904),
                                .init(color: ColorToken.irisBottom, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: irisSize, height: irisSize)
                    .position(x: irisSize / 2, y: -0.94 + (irisSize / 2))

                IrisTextureView(irisDiameter: irisSize)
                    .frame(width: irisSize, height: irisSize)
                    .position(x: 0.94 + (irisSize / 2), y: -4.24 + (irisSize / 2))

                PupilView(diameter: configuration.pupilDiameter)
                    .position(
                        x: (30.45 + (146.16 / 2)) * scale,
                        y: (-31.39 + (146.16 / 2)) * scale
                    )

                Circle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color(red: 150 / 255, green: 92 / 255, blue: 34 / 255).opacity(0), location: 0.3204),
                                .init(color: ColorToken.goldenReflection, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: irisSize, height: irisSize)
                    .position(x: irisSize / 2, y: -0.94 + (irisSize / 2))

                Circle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0), location: 0.3204),
                                .init(color: ColorToken.topShadow.opacity(0.9), location: 0.7703),
                                .init(color: ColorToken.topShadow.opacity(0.9), location: 1)
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: irisSize, height: irisSize)
                    .position(x: irisSize / 2, y: -0.94 + (irisSize / 2))

                if configuration.showsLargeHighlight {
                    Circle()
                        .fill(ColorToken.largeHighlight)
                        .frame(width: 62.93 * scale, height: 62.93 * scale)
                        .position(
                            x: (34.51 + (62.93 / 2)) * scale,
                            y: (-114.62 + (62.93 / 2)) * scale
                        )
                }

                if configuration.showsSmallHighlights {
                    SmallHighlightsView(color: ColorToken.largeHighlight)
                        .frame(width: 143.66, height: 162.40)
                        .scaleEffect(scale)
                        .position(
                            x: (10.15 + (143.66 / 2)) * scale,
                            y: (-45.60 + (162.40 / 2)) * scale
                        )
                }

                if configuration.showsSparkles {
                    SparklesView(color: ColorToken.sparkle)
                        .frame(width: 152.25, height: 115.71)
                        .scaleEffect(scale)
                        .position(
                            x: (58.87 + (152.25 / 2)) * scale,
                            y: (-23.27 + (115.71 / 2)) * scale
                        )
                }
            }
        }
    }
}
#endif

private struct FlattenedIrisTextureView: View {
    // Both eyes share the same immutable texture. Rasterize its 64 blurred rays
    // once, rather than rebuilding the layers while the gaze moves.
    private static let cachedTexture: CGImage? = {
        let size = FinalIrisTextureGeometry.sourceSize
        let renderer = ImageRenderer(content: IrisRayCanvas()
            .frame(width: size.width, height: size.height))
        renderer.scale = 2
        renderer.isOpaque = false
        return renderer.cgImage
    }()

    var body: some View {
        if let texture = Self.cachedTexture {
            Image(decorative: texture, scale: 2)
                .resizable()
                .interpolation(.high)
        } else {
            IrisRayCanvas()
        }
    }
}

private struct IrisRayCanvas: View {
    private static let rayBlurRadius = FigmaLayerBlur.radius(figmaRadius: 3.186851)
    private let rayColor = Color(red: 1, green: 204 / 255, blue: 135 / 255)

    init() {
        assert(FinalIrisTextureGeometry.finalIrisRays.count == 64)
        assert(FinalIrisTextureGeometry.finalIrisRays.allSatisfy { $0.points.count == 4 })
    }

    var body: some View {
        Canvas { context, size in
            let sourceSize = FinalIrisTextureGeometry.sourceSize
            let scaleX = size.width / sourceSize.width
            let scaleY = size.height / sourceSize.height
            let gradient = Gradient(stops: [
                .init(color: rayColor.opacity(0), location: 0),
                .init(color: rayColor.opacity(0.5), location: 0.4904),
                .init(color: rayColor.opacity(0), location: 1)
            ])

            for ray in FinalIrisTextureGeometry.finalIrisRays {
                var path = Path()
                path.move(to: scaled(ray.points[0], x: scaleX, y: scaleY))

                for point in ray.points.dropFirst() {
                    path.addLine(to: scaled(point, x: scaleX, y: scaleY))
                }

                path.closeSubpath()
                context.drawLayer { rayContext in
                    rayContext.addFilter(.blur(radius: Self.rayBlurRadius))
                    rayContext.fill(
                        path,
                        with: .linearGradient(
                            gradient,
                            startPoint: scaled(ray.gradientStart, x: scaleX, y: scaleY),
                            endPoint: scaled(ray.gradientEnd, x: scaleX, y: scaleY)
                        )
                    )
                }
            }
        }
    }

    private func scaled(_ point: CGPoint, x scaleX: CGFloat, y scaleY: CGFloat) -> CGPoint {
        CGPoint(x: point.x * scaleX, y: point.y * scaleY)
    }
}

private struct IrisTextureView: View {
    private static let rayRotations: [Double] = [0, 45, 90, 135, -45, -90, -135, -180]
    private static let groupRotations: [Double] = [0, 21.61, 33.48, 55.99, -5.94, 15.67, 27.55, 50.05]

    let irisDiameter: CGFloat

    var body: some View {
        ZStack {
            ForEach(Self.groupRotations, id: \.self) { groupRotation in
                ZStack {
                    ForEach(Self.rayRotations, id: \.self) { rayRotation in
                        IrisRayShape()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: rayColor.opacity(0), location: 0),
                                        .init(color: rayColor, location: 0.4904),
                                        .init(color: rayColor.opacity(0), location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 6.13151, height: 85.36952)
                            .offset(y: 85.36952 / 2)
                            .rotationEffect(.degrees(rayRotation))
                    }
                }
                .rotationEffect(.degrees(groupRotation))
            }
        }
        .opacity(0.5)
        .scaleEffect(irisDiameter / 207.06)
    }

    private var rayColor: Color {
        Color(red: 1, green: 204 / 255, blue: 135 / 255)
    }
}

private struct FinalPupilView: View {
    private static let gradientTransform = FigmaGradientTransform(
        m00: 0, m01: 1, m02: 0,
        m10: -1, m11: 0, m12: 1
    )

    let ellipseFrame: CGRect

    var body: some View {
        let gradientVector = Self.gradientTransform.vector

        ZStack(alignment: .topLeading) {
            Circle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(
                                color: Color(red: 39 / 255, green: 29 / 255, blue: 30 / 255),
                                location: 0.568573
                            ),
                            .init(
                                color: Color(red: 65 / 255, green: 27 / 255, blue: 16 / 255),
                                location: 1
                            )
                        ],
                        startPoint: gradientVector.start,
                        endPoint: gradientVector.end
                    )
                )
                .canonicalFrame(ellipseFrame)
        }
    }
}

private struct EmotionOverlayShape: Shape {
    let commands: [FlattenedPathCommand]

    func path(in rect: CGRect) -> Path {
        var path = Path()

        for command in commands {
            switch command {
            case let .move(point):
                path.move(to: point)
            case let .line(point):
                path.addLine(to: point)
            case let .curve(to, control1, control2):
                path.addCurve(to: to, control1: control1, control2: control2)
            case .close:
                path.closeSubpath()
            }
        }

        return path
    }
}

private enum EmotionScleraLayout {
    static let size = CGSize(
        width: 300.9827026575342,
        height: 293.5890410958904
    )
    static let leftOrigin = CGPoint(
        x: 56.21969863013699,
        y: 50.561643835616444
    )
    static let rightOrigin = CGPoint(
        x: 477.3423507123287,
        y: 50.561643835616444
    )

    static func origin(for eye: EyeSide) -> CGPoint {
        eye == .left ? leftOrigin : rightOrigin
    }
}

/// A single aperture clips the sclera, iris and highlights together. Rounding
/// the aperture also softens the pointed junction of the lids and outer eye.
private struct EyeApertureMask: View {
    let eye: EyeSide
    let configuration: EyeConfiguration

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            var sclera = FinalScleraShape().path(in: bounds)
            if eye == .left {
                sclera = sclera.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0))
            }
            // Filter the completed silhouette, not separate eye/eyelid edges.
            context.addFilter(.alphaThreshold(min: 0.5, color: .white))
            context.addFilter(.blur(radius: size.width * 0.017))
            context.drawLayer { layer in
                layer.fill(sclera, with: .color(.white))
                layer.blendMode = .destinationOut
                let sourceOrigin = EmotionScleraLayout.origin(for: eye)
                let scale = size.width / EmotionScleraLayout.size.width
                let overlays = EyeConfiguration.positiveLidOverlays
                    + Emotion.disappointed.eyeConfiguration.overlays
                    + Emotion.angry.eyeConfiguration.overlays
                for overlay in overlays where overlay.eye == eye {
                    let progress: CGFloat
                    switch overlay.role {
                    case .positiveLower: progress = configuration.lowerLidProgress
                    case .positiveUpper: progress = configuration.upperLidProgress
                    case .disappointed: progress = configuration.disappointedLidProgress
                    case .angry: progress = configuration.angryLidProgress
                    }
                    guard progress > 0 else { continue }
                    let translation = EyelidMotionSpec.spec(for: overlay.role).hiddenTranslationY * (1 - progress)
                    let path = EmotionOverlayShape(commands: overlay.commands).path(in: .zero)
                        .applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                                  tx: -sourceOrigin.x * scale,
                                                  ty: (translation - sourceOrigin.y) * scale))
                    layer.fill(path, with: .color(.white))
                }
            }
        }
    }
}

/// The blink covers all expression layers in the same coordinates as the eyes.
private struct StageBlinkCoverView: View {
    let progress: CGFloat
    let phase: BlinkPresentationPhase
    var winkProgress: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(FinalEyesStage.Layout.placements.indices, id: \.self) { index in
                let placement = FinalEyesStage.Layout.placements[index]
                let size = FinalEyesStage.Layout.finalScleraSize
                BlinkOverlay(eye: placement.eye, progress: index == 0 ? max(progress, winkProgress) : progress, phase: phase)
                    .frame(width: size.width, height: size.height)
                    // A rectangular cover also hides the aperture's antialiased
                    // outer edge. Re-masking to the sclera exposed a white rim.
                    .clipped()
                    .position(x: placement.scleraOrigin.x + size.width / 2,
                              y: placement.scleraOrigin.y + size.height / 2)

            }
        }
        .allowsHitTesting(false)
    }
}

private struct PupilView: View {
    let diameter: CGFloat
    var ellipseFrame: CGRect?

    init(diameter: CGFloat, ellipseFrame: CGRect? = nil) {
        self.diameter = diameter
        self.ellipseFrame = ellipseFrame
    }

    var body: some View {
        if let ellipseFrame {
            ZStack(alignment: .topLeading) {
                pupilEllipse
                    .canonicalFrame(ellipseFrame)
            }
        } else {
            pupilEllipse
                .frame(width: diameter + 8.52, height: diameter + 8.52)
        }
    }

    private var pupilEllipse: some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(
                            color: Color(red: 39 / 255, green: 29 / 255, blue: 30 / 255),
                            location: 0.5686
                        ),
                        .init(
                            color: Color(red: 65 / 255, green: 27 / 255, blue: 16 / 255),
                            location: 1
                        )
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
    }
}

private struct FinalSmallHighlightsView: View {
    private enum Layout {
        static let firstSize = CGSize(
            width: 94.48770142,
            height: 113.38523865
        )
        static let firstTransform = CGAffineTransform(
            a: -0.36247060,
            b: 0.93199521,
            c: -0.93199521,
            d: -0.36247060,
            tx: 240.50767184,
            ty: 41.09898100
        )
        static let secondSize = CGSize(
            width: 59.97386551,
            height: 62.77251434
        )
        static let secondTransform = CGAffineTransform(
            a: -0.96161139,
            b: 0.27441487,
            c: -0.27441487,
            d: -0.96161139,
            tx: 323.56040622,
            ty: 197.52280912
        )
        static let circular = CGRect(
            x: -0.00008205,
            y: 301.75169095926685,
            width: 64.00779724,
            height: 64.00779724
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            FinalSmallHighlightShape(
                nodeSize: Layout.firstSize,
                relativeTransform: Layout.firstTransform
            )
                .fill(Color(red: 254 / 255, green: 254 / 255, blue: 254 / 255))
                .opacity(0.2)

            FinalSmallHighlightShape(
                nodeSize: Layout.secondSize,
                relativeTransform: Layout.secondTransform
            )
                .fill(Color(red: 254 / 255, green: 254 / 255, blue: 254 / 255))
                .opacity(0.2)

            Circle()
                .fill(
                    Color(
                        red: 1,
                        green: 0.9222154,
                        blue: 0.85415417
                    )
                    .opacity(0.1899999976)
                )
                .canonicalFrame(Layout.circular)
        }
    }
}

private struct FinalSparklesView: View {
    private enum ColorToken {
        static let star = Color(red: 1, green: 232 / 255, blue: 198 / 255)
        static let dot = Color(red: 1, green: 235 / 255, blue: 218 / 255)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            SparkleShape()
                .fill(ColorToken.star)
                .canonicalFrame(
                    CGRect(
                        x: 13.71484375,
                        y: 0,
                        width: 82.296,
                        height: 96.012
                    )
                )

            SparkleShape()
                .fill(ColorToken.star)
                .canonicalFrame(
                    CGRect(
                        x: 297.1796875,
                        y: 137.15966796875,
                        width: 45.720,
                        height: 50.292
                    )
                )

            SparkleShape()
                .fill(ColorToken.star)
                .canonicalFrame(
                    CGRect(
                        x: 233.171875,
                        y: 192.0234375,
                        width: 36.576,
                        height: 41.148
                    )
                )

            Circle()
                .fill(ColorToken.dot.opacity(0.7))
                .canonicalFrame(
                    CGRect(
                        x: 82.294921875,
                        y: 96.01220703125,
                        width: 27.432,
                        height: 27.432
                    )
                )
                .blur(radius: FigmaLayerBlur.radius(figmaRadius: 4.5719862))

            Circle()
                .fill(ColorToken.dot)
                .canonicalFrame(
                    CGRect(
                        x: 41.1484375,
                        y: 233.17138671875,
                        width: 27.432,
                        height: 27.432
                    )
                )
                .blur(radius: FigmaLayerBlur.radius(figmaRadius: 4.5719862))

            Circle()
                .fill(ColorToken.dot)
                .canonicalFrame(
                    CGRect(
                        x: 0,
                        y: 91.43962860107422,
                        width: 18.288,
                        height: 18.288
                    )
                )
                .blur(radius: FigmaLayerBlur.radius(figmaRadius: 4.5719862))
        }
    }
}

private struct SmallHighlightsView: View {
    let color: Color

    var body: some View {
        ZStack {
            SmallHighlightShape()
                .fill(color)
                .frame(width: 41.9526, height: 50.3431)
                .rotationEffect(.degrees(-111.25))
                .offset(x: -54, y: 47)

            SmallHighlightShape()
                .fill(color)
                .frame(width: 26.63, height: 27.87)
                .rotationEffect(.degrees(-164.07))
                .offset(x: 51, y: 42)

            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
                .offset(x: 68, y: 11)
        }
        .opacity(0.2)
    }
}

private struct SparklesView: View {
    let color: Color

    var body: some View {
        ZStack {
            SparkleShape()
                .fill(color)
                .frame(width: 36.54, height: 42.63)
                .offset(x: 48, y: -40)

            SparkleShape()
                .fill(color)
                .frame(width: 20.5, height: 23.91)
                .offset(x: 72, y: -5)

            SparkleShape()
                .fill(color)
                .frame(width: 13.2, height: 15.4)
                .offset(x: 43, y: 9)

            Circle()
                .fill(color)
                .frame(width: 7.5, height: 7.5)
                .offset(x: 70, y: 23)

            Circle()
                .fill(color)
                .frame(width: 4.5, height: 4.5)
                .offset(x: 30, y: 26)
        }
    }
}

#if DEBUG && OSO_LEGACY_PORTRAIT_EYES
private struct EmotionEyelidView: View {
    let placements: [EyelidPlacement]
    let scleraFrames: [RotatedFrame]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(placements.indices, id: \.self) { index in
                eyelidShape(for: placements[index].kind)
                    .figmaFrame(placements[index].frame)
            }
        }
        .mask {
            ZStack(alignment: .topLeading) {
                ForEach(scleraFrames.indices, id: \.self) { index in
                    ScleraShape()
                        .fill(.white)
                        .figmaFrame(scleraFrames[index])
                }
            }
        }
    }

    @ViewBuilder
    private func eyelidShape(for kind: EyelidPlacement.Kind) -> some View {
        switch kind {
        case .smiling:
            SmilingEyelidShape()
                .fill(.black)
        case .smilingOuter:
            SmilingOuterEyelidShape()
                .fill(.black)
        case .disappointed:
            DisappointedEyelidShape()
                .fill(.black)
        case .angry:
            Rectangle()
                .fill(.black)
        }
    }
}
#endif

private struct ClosedExpressionStage: View {
    let upProgress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(FinalEyesStage.Layout.placements.indices, id: \.self) { index in
                let placement = FinalEyesStage.Layout.placements[index]
                let size = FinalEyesStage.Layout.finalScleraSize
                ClosedExpressionLine(upProgress: upProgress)
                    .stroke(.white, style: StrokeStyle(lineWidth: size.height * 0.080, lineCap: .round))
                    .frame(width: size.width, height: size.height)
                    .position(x: placement.scleraOrigin.x + size.width / 2,
                              y: placement.scleraOrigin.y + size.height / 2)
            }
        }
        .frame(width: FinalEyesStage.Layout.stageSize.width,
               height: FinalEyesStage.Layout.stageSize.height)
        .allowsHitTesting(false)
    }
}

private struct BlinkOverlay: View, Animatable {
    let eye: EyeSide
    var progress: CGFloat
    let phase: BlinkPresentationPhase

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                CurvedBlinkEyelidShape(layer: .upper, progress: progress)
                    .fill(.black)
                CurvedBlinkEyelidShape(layer: .lower, progress: progress)
                    .fill(.black)
                // A closed eyelid stays visible against the black pet background.
                Group {
                    if phase == .nod {
                        ClosedExpressionLine(upProgress: 0)
                            .stroke(.white, style: StrokeStyle(
                                lineWidth: proxy.size.height * 0.080, lineCap: .round
                            ))
                    } else {
                        ClosedEyeLine()
                            .stroke(.white.opacity(0.85), style: StrokeStyle(
                                lineWidth: proxy.size.height * 0.055, lineCap: .round
                            ))
                    }
                }
                .opacity(min(max((progress - 0.985) / 0.015, 0), 1))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ClosedEyeLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.14, y: rect.minY + rect.height * 0.54))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.86, y: rect.minY + rect.height * 0.54),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.65)
        )
        return path
    }
}

private extension View {
    func canonicalFrame(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }

}

private extension Emotion {
    var accessibilityName: String {
        switch self {
        case .idle: "기본"
        case .greeting: "반가움"
        case .happy: "행복"
        case .surprised: "놀람"
        case .questioned: "궁금함"
        case .disappointed: "실망"
        case .angry: "화남"
        case .expectation: "기대"
        case .dizzy: "어지러움"
        case .closedDownFast: "빠르게 감은 눈"
        case .closedDownSlow: "천천히 감은 눈"
        case .closedUp: "웃으며 감은 눈"
        }
    }
}

#if DEBUG
private struct EyesPreviewCanvas: View {
    let emotion: Emotion

    var body: some View {
        ZStack {
            Color.black
            YangpacaEyesView(emotion: emotion)
        }
        .frame(width: 874, height: 402)
    }
}

#Preview("Idle Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .idle)
}

#Preview("Greeting Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .greeting)
}

#Preview("Happy Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .happy)
}

#Preview("Surprised Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .surprised)
}

#Preview("Questioned Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .questioned)
}

#Preview("Disappointed Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .disappointed)
}

#Preview("Angry Landscape Validation · 874×402") {
    EyesPreviewCanvas(emotion: .angry)
}
#endif
