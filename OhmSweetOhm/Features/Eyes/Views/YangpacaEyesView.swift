import SwiftUI

struct YangpacaEyesView: View {
    private enum Layout {
        static let landscapeDesignSize = CGSize(width: 874, height: 402)
        static let finalStageSize = CGSize(width: 1679, height: 704)
    }

    let emotion: OSOEmotion
    var transitionProgress: CGFloat = 1
    var blinkProgress: CGFloat = 0
    var blinkPresentationPhase: OSOBlinkPresentationPhase = .transition
    var tensionOffsetX: CGFloat = 0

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
            let progress = emotion == .idle
                ? CGFloat.zero
                : min(max(transitionProgress, 0), 1)
            let configuration = interpolatedConfiguration(progress: progress)

            ZStack {
                OSOFinalEyesStage(
                    configuration: configuration,
                    transitionProgress: progress,
                    blinkProgresses: [blinkProgress, blinkProgress],
                    blinkPresentationPhase: blinkPresentationPhase,
                    renderScale: stageScale
                )
                .frame(
                    width: Layout.finalStageSize.width,
                    height: Layout.finalStageSize.height
                )
                .scaleEffect(stageScale)

                if configuration.showsHeartHighlights, progress > 0 {
                    OSOPositiveHeartHighlightsView(progress: progress)
                        .frame(
                            width: Layout.landscapeDesignSize.width,
                            height: Layout.landscapeDesignSize.height
                        )
                        .scaleEffect(canvasScale)
                }

                OSOEmotionOverlayView(
                    placements: emotion.eyeConfiguration.overlays,
                    progress: progress
                )
                    .frame(
                        width: Layout.landscapeDesignSize.width,
                        height: Layout.landscapeDesignSize.height
                    )
                    .scaleEffect(canvasScale)

                if emotion == .greeting || emotion == .happy {
                    OSOPositiveBlinkCoverView(
                        progress: blinkProgress,
                        phase: blinkPresentationPhase
                    )
                        .frame(
                            width: Layout.landscapeDesignSize.width,
                            height: Layout.landscapeDesignSize.height
                        )
                        .scaleEffect(canvasScale)
                }
            }
            .offset(x: tensionOffsetX * canvasScale)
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

    private func interpolatedConfiguration(progress: CGFloat) -> OSOEyeConfiguration {
        let idle = OSOEmotion.idle.eyeConfiguration
        let target = emotion.eyeConfiguration

        if progress <= 0 { return idle }
        if progress >= 1 { return target }

        let idlePupilFrames = idle.pupilEllipseFrames
            ?? Array(repeating: idle.pupil.ellipseFrame, count: 2)
        let targetPupilFrames = target.pupilEllipseFrames
            ?? Array(repeating: target.pupil.ellipseFrame, count: 2)

        return OSOEyeConfiguration(
            irisAssemblyScale: interpolate(
                idle.irisAssemblyScale,
                target.irisAssemblyScale,
                progress
            ),
            pupil: OSOPupilVisualOverride(
                ellipseFrame: interpolate(
                    idle.pupil.ellipseFrame,
                    target.pupil.ellipseFrame,
                    progress
                ),
                figmaBlurRadius: interpolate(
                    idle.pupil.figmaBlurRadius,
                    target.pupil.figmaBlurRadius,
                    progress
                ),
                layerScale: interpolate(
                    idle.pupil.layerScale,
                    target.pupil.layerScale,
                    progress
                )
            ),
            showsLargeHighlight: target.showsLargeHighlight,
            showsSmallHighlights: target.showsSmallHighlights,
            showsSparkles: target.showsSparkles,
            showsHeartHighlights: target.showsHeartHighlights,
            irisAssemblyOffsets: zip(
                idle.irisAssemblyOffsets,
                target.irisAssemblyOffsets
            ).map { interpolate($0, $1, progress) },
            pupilOffsets: zip(
                idle.pupilOffsets,
                target.pupilOffsets
            ).map { interpolate($0, $1, progress) },
            pupilEllipseFrames: zip(
                idlePupilFrames,
                targetPupilFrames
            ).map { interpolate($0, $1, progress) },
            overlays: target.overlays
        )
    }

    private func interpolate(_ from: CGFloat, _ to: CGFloat, _ progress: CGFloat) -> CGFloat {
        from + ((to - from) * progress)
    }

    private func interpolate(_ from: CGRect, _ to: CGRect, _ progress: CGFloat) -> CGRect {
        CGRect(
            x: interpolate(from.origin.x, to.origin.x, progress),
            y: interpolate(from.origin.y, to.origin.y, progress),
            width: interpolate(from.width, to.width, progress),
            height: interpolate(from.height, to.height, progress)
        )
    }

    private func interpolate(_ from: CGSize, _ to: CGSize, _ progress: CGFloat) -> CGSize {
        CGSize(
            width: interpolate(from.width, to.width, progress),
            height: interpolate(from.height, to.height, progress)
        )
    }
}

struct OSOAnimatedEyesView: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @ObservedObject var presentationController: OSOEmotionPresentationController

    var body: some View {
        YangpacaEyesView(
            emotion: presentationController.displayedEmotion,
            transitionProgress: presentationController.transitionProgress,
            blinkProgress: presentationController.blinkProgress,
            blinkPresentationPhase: presentationController.blinkPresentationPhase,
            tensionOffsetX: presentationController.tensionOffsetX
        )
        .task {
            presentationController.start(reducesMotion: accessibilityReduceMotion)
        }
        .onChange(of: accessibilityReduceMotion) { _, reducesMotion in
            presentationController.setReducesMotion(reducesMotion)
        }
        .onDisappear {
            presentationController.stop()
        }
    }
}

private struct OSOFinalEyesStage: View {
    private enum Layout {
        static let stageSize = CGSize(width: 1679, height: 704)
        static let finalScleraSize = CGSize(width: 578.203613, height: 564)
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

    private struct FinalEyePlacement {
        let eye: OSOEyeSide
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

    let configuration: OSOEyeConfiguration
    let transitionProgress: CGFloat
    let blinkProgresses: [CGFloat]
    let blinkPresentationPhase: OSOBlinkPresentationPhase

    init(
        configuration: OSOEyeConfiguration,
        transitionProgress: CGFloat,
        blinkProgresses: [CGFloat],
        blinkPresentationPhase: OSOBlinkPresentationPhase,
        renderScale: CGFloat
    ) {
        self.configuration = configuration
        self.transitionProgress = transitionProgress
        self.blinkProgresses = blinkProgresses
        self.blinkPresentationPhase = blinkPresentationPhase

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

                OSOFinalEyeCompositionView(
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
                        x: placement.irisAssemblyOrigin.x + irisOffset.width,
                        y: placement.irisAssemblyOrigin.y + irisOffset.height
                    ),
                    irisAssemblySize: Layout.finalIrisGroupSize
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

private struct OSOFinalEyeCompositionView: View {
    private static let scleraSize = CGSize(width: 578.203613, height: 564)

    let eye: OSOEyeSide
    let configuration: OSOEyeConfiguration
    let transitionProgress: CGFloat
    let blinkProgress: CGFloat
    let blinkPresentationPhase: OSOBlinkPresentationPhase
    let scleraScaleX: CGFloat
    let pupilOffset: CGSize
    let pupilEllipseFrame: CGRect
    let irisAssemblyOrigin: CGPoint
    let irisAssemblySize: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            OSOFinalScleraView(effectScale: 1)
                .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
                .scaleEffect(x: scleraScaleX, y: 1, anchor: .center)
                .position(x: Self.scleraSize.width / 2, y: Self.scleraSize.height / 2)

            if configuration.irisAssemblyScale == 1 {
                OSOCanonicalIrisAssemblyView(
                    configuration: configuration,
                    transitionProgress: transitionProgress,
                    pupilOffset: pupilOffset,
                    pupilEllipseFrame: pupilEllipseFrame
                )
                    .frame(width: irisAssemblySize.width, height: irisAssemblySize.height)
                    .position(
                        x: irisAssemblyOrigin.x + (irisAssemblySize.width / 2),
                        y: irisAssemblyOrigin.y + (irisAssemblySize.height / 2)
                    )
            } else {
                OSOCanonicalIrisAssemblyView(
                    configuration: configuration,
                    transitionProgress: transitionProgress,
                    pupilOffset: pupilOffset,
                    pupilEllipseFrame: pupilEllipseFrame
                )
                    .frame(width: irisAssemblySize.width, height: irisAssemblySize.height)
                    .scaleEffect(configuration.irisAssemblyScale, anchor: .center)
                    .position(
                        x: irisAssemblyOrigin.x + (irisAssemblySize.width / 2),
                        y: irisAssemblyOrigin.y + (irisAssemblySize.height / 2)
                    )
            }

            OSOBlinkOverlay(
                eye: eye,
                progress: blinkProgress,
                phase: blinkPresentationPhase
            )
                .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
                .position(x: Self.scleraSize.width / 2, y: Self.scleraSize.height / 2)
        }
        .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
        .mask {
            OSOFinalScleraShape()
                .fill(.white)
                .frame(width: Self.scleraSize.width, height: Self.scleraSize.height)
                .scaleEffect(x: scleraScaleX, y: 1, anchor: .center)
        }
    }
}

private struct OSOFinalScleraView: View {
    let effectScale: CGFloat

    var body: some View {
        OSOFinalScleraShape()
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

private struct OSOFigmaGradientTransform {
    let m00: CGFloat
    let m01: CGFloat
    let m02: CGFloat
    let m10: CGFloat
    let m11: CGFloat
    let m12: CGFloat

    var vector: OSOGradientVector {
        OSOGradientVector(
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

private struct OSOGradientVector {
    let start: UnitPoint
    let end: UnitPoint
}

private struct OSOFigmaCircleInnerShadow: View {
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

private struct OSOCanonicalIrisAssemblyView: View {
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
        static let topShadow = CGRect(
            x: 0,
            y: 2.125,
            width: 466.343,
            height: 466.343
        )
        static let topShadowLeaf = CGRect(
            x: -2.125,
            y: 1.06250024,
            width: 466.342529,
            height: 466.342529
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
        static let irisBase = OSOFigmaGradientTransform(
            m00: 0, m01: 1, m02: 0,
            m10: -1, m11: 0, m12: 1
        )
        static let topShadow = OSOFigmaGradientTransform(
            m00: 0.015979, m01: 2.162444, m02: -1.018157,
            m10: -2.162444, m11: 0.015979, m12: 1.290506
        )
        static let goldenReflection = OSOFigmaGradientTransform(
            m00: -0.921240, m01: 1.942501, m02: -0.594151,
            m10: -1.942501, m11: -0.921240, m12: 2.155762
        )
    }

    let configuration: OSOEyeConfiguration
    let transitionProgress: CGFloat
    let pupilOffset: CGSize
    let pupilEllipseFrame: CGRect

    var body: some View {
        let irisVector = GradientTransform.irisBase.vector
        let topShadowVector = GradientTransform.topShadow.vector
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

                OSOFigmaCircleInnerShadow(
                    color: .black.opacity(0.25),
                    radius: 17.373546600341797,
                    spread: 22.85993003845215
                )
            }
                .canonicalFrame(Layout.irisBase)

            // 1. Iris Texture
            OSOFlattenedIrisTextureView()
                .canonicalFrame(Layout.irisTexture)

            // 2. Pupil
            OSOFinalPupilView(
                ellipseFrame: pupilEllipseFrame
            )
                .canonicalFrame(Layout.pupil)
                .scaleEffect(configuration.pupil.layerScale, anchor: .center)
                .offset(pupilOffset)
                .blur(
                    radius: OSOFigmaLayerBlur.radius(
                        figmaRadius: configuration.pupil.figmaBlurRadius
                    )
                )

            // 3. Top Shadow — its final Figma transform is 180 degrees.
            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0), location: 0.320413),
                                .init(color: ColorToken.topShadow.opacity(0.9), location: 0.770257)
                            ],
                            startPoint: topShadowVector.start,
                            endPoint: topShadowVector.end
                        )
                    )
                    .canonicalFrame(Layout.topShadowLeaf)
            }
                .frame(
                    width: Layout.topShadow.width,
                    height: Layout.topShadow.height,
                    alignment: .topLeading
                )
                .position(x: Layout.topShadow.midX, y: Layout.topShadow.midY)
                .rotationEffect(.degrees(180))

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

            // 5. Large Highlight
            if configuration.showsLargeHighlight || transitionProgress <= 0 {
                Circle()
                    .fill(
                        Color(
                            red: 1,
                            green: 0.94523984,
                            blue: 0.90074742
                        )
                    )
                    .canonicalFrame(Layout.largeHighlight)
                    .blur(
                        radius: OSOFigmaLayerBlur.radius(
                            figmaRadius: 8.686773300170898
                        )
                    )
            } else if transitionProgress < 1 {
                Circle()
                    .fill(
                        Color(
                            red: 1,
                            green: 0.94523984,
                            blue: 0.90074742
                        )
                    )
                    .canonicalFrame(Layout.largeHighlight)
                    .blur(
                        radius: OSOFigmaLayerBlur.radius(
                            figmaRadius: 8.686773300170898
                        )
                    )
                    .scaleEffect(
                        1 - (0.15 * transitionProgress)
                    )
                    .opacity(1 - transitionProgress)
            }

            // 6. Small Highlights
            if configuration.showsSmallHighlights {
                OSOFinalSmallHighlightsView()
                    .canonicalFrame(Layout.smallHighlights)
            }

            // 7. Sparkles
            if configuration.showsSparkles || transitionProgress <= 0 {
                OSOFinalSparklesView()
                    .canonicalFrame(Layout.sparkles)
            } else if transitionProgress < 1 {
                OSOFinalSparklesView()
                    .canonicalFrame(Layout.sparkles)
                    .opacity(1 - transitionProgress)
            }

        }
        .frame(width: Layout.assemblySize.width, height: Layout.assemblySize.height)
    }
}

// Kept outside the production target while the old portrait renderer is being
// removed from historical validation snapshots.
#if DEBUG && OSO_LEGACY_PORTRAIT_EYES
private struct OSOEyesCanvasView: View {
    let configuration: OSOEyeConfiguration
    let blinkProgress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(configuration.eyes.indices, id: \.self) { index in
                OSOSingleEyeView(
                    eye: index == 0 ? .left : .right,
                    placement: configuration.eyes[index],
                    configuration: configuration,
                    blinkProgress: blinkProgress
                )
            }

            OSOEmotionEyelidView(
                placements: configuration.eyelids,
                scleraFrames: configuration.eyes.map(\.sclera)
            )
        }
    }
}

private struct OSOSingleEyeView: View {
    let eye: OSOEyeSide
    let placement: OSOEyePlacement
    let configuration: OSOEyeConfiguration
    let blinkProgress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            OSOScleraShape()
                .fill(.white)
                .figmaFrame(placement.sclera)

            OSOIrisAssemblyView(configuration: configuration)
                .figmaFrame(placement.irisAssembly)

            OSOBlinkOverlay(
                eye: eye,
                progress: blinkProgress,
                phase: .generalClosing
            )
                .figmaFrame(placement.sclera)
        }
        .mask {
            OSOScleraShape()
                .fill(.white)
                .figmaFrame(placement.sclera)
        }
    }
}

private struct OSOIrisAssemblyView: View {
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

    let configuration: OSOEyeConfiguration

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

                OSOIrisTextureView(irisDiameter: irisSize)
                    .frame(width: irisSize, height: irisSize)
                    .position(x: 0.94 + (irisSize / 2), y: -4.24 + (irisSize / 2))

                OSOPupilView(diameter: configuration.pupilDiameter)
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
                    OSOSmallHighlightsView(color: ColorToken.largeHighlight)
                        .frame(width: 143.66, height: 162.40)
                        .scaleEffect(scale)
                        .position(
                            x: (10.15 + (143.66 / 2)) * scale,
                            y: (-45.60 + (162.40 / 2)) * scale
                        )
                }

                if configuration.showsSparkles {
                    OSOSparklesView(color: ColorToken.sparkle)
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

private struct OSOFlattenedIrisTextureView: View {
    private static let rayBlurRadius = OSOFigmaLayerBlur.radius(figmaRadius: 3.186851)
    private let rayColor = Color(red: 1, green: 204 / 255, blue: 135 / 255)

    init() {
        assert(OSOFinalIrisTextureGeometry.finalIrisRays.count == 64)
        assert(OSOFinalIrisTextureGeometry.finalIrisRays.allSatisfy { $0.points.count == 4 })
    }

    var body: some View {
        Canvas { context, size in
            let sourceSize = OSOFinalIrisTextureGeometry.sourceSize
            let scaleX = size.width / sourceSize.width
            let scaleY = size.height / sourceSize.height
            let gradient = Gradient(stops: [
                .init(color: rayColor.opacity(0), location: 0),
                .init(color: rayColor.opacity(0.5), location: 0.4904),
                .init(color: rayColor.opacity(0), location: 1)
            ])

            for ray in OSOFinalIrisTextureGeometry.finalIrisRays {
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

private struct OSOIrisTextureView: View {
    private static let rayRotations: [Double] = [0, 45, 90, 135, -45, -90, -135, -180]
    private static let groupRotations: [Double] = [0, 21.61, 33.48, 55.99, -5.94, 15.67, 27.55, 50.05]

    let irisDiameter: CGFloat

    var body: some View {
        ZStack {
            ForEach(Self.groupRotations, id: \.self) { groupRotation in
                ZStack {
                    ForEach(Self.rayRotations, id: \.self) { rayRotation in
                        OSOIrisRayShape()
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

private struct OSOFinalPupilView: View {
    private static let gradientTransform = OSOFigmaGradientTransform(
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

private struct OSOPositiveHeartHighlightsView: View {
    private enum Layout {
        static let largeFrames = [
            CGRect(x: 143.612950499, y: 121.327072571, width: 79.315336845, height: 74.245695723),
            CGRect(x: 524.800206718, y: 121.327072571, width: 79.315336845, height: 74.245695723)
        ]
        static let smallFrames = [
            CGRect(x: 285.001159657, y: 266.338197029, width: 20.690957438, height: 18.561423931),
            CGRect(x: 666.188415876, y: 266.338197029, width: 20.690957438, height: 18.561423931)
        ]
    }

    let progress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Layout.largeFrames.indices, id: \.self) { index in
                if progress >= 1 {
                    OSOHeartHighlightShape()
                        .fill(Color(red: 1, green: 0.96499, blue: 0.93436))
                        .canonicalFrame(Layout.largeFrames[index])
                        .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 2))
                } else {
                    OSOHeartHighlightShape()
                        .fill(Color(red: 1, green: 0.96499, blue: 0.93436))
                        .canonicalFrame(Layout.largeFrames[index])
                        .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 2))
                        .scaleEffect(0.7 + (0.3 * progress))
                        .opacity(progress)
                }
            }

            ForEach(Layout.smallFrames.indices, id: \.self) { index in
                if progress >= 1 {
                    OSOHeartHighlightShape()
                        .fill(Color(red: 1, green: 0.92222, blue: 0.85415))
                        .canonicalFrame(Layout.smallFrames[index])
                        .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 2))
                } else {
                    OSOHeartHighlightShape()
                        .fill(Color(red: 1, green: 0.92222, blue: 0.85415))
                        .canonicalFrame(Layout.smallFrames[index])
                        .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 2))
                        .scaleEffect(0.7 + (0.3 * progress))
                        .opacity(progress)
                }
            }
        }
        .frame(width: 874, height: 402)
    }
}

private struct OSOEmotionOverlayView: View {
    let placements: [OSOFlattenedEmotionOverlay]
    let progress: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(placements.indices, id: \.self) { index in
                let placement = placements[index]

                OSOEmotionOverlayShape(commands: placement.commands)
                    .fill(.black)
                    .offset(
                        y: OSOEyelidMotionSpec.spec(for: placement.role)
                            .hiddenTranslationY * (1 - progress)
                    )
                    .mask {
                        OSOEmotionScleraMask(eye: placement.eye)
                    }
                    // The overlay must exist before the animated progress update.
                    // Otherwise SwiftUI's default insertion transition adds an
                    // opacity fade on top of the physical translation.
                    .transition(.identity)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct OSOEmotionOverlayShape: Shape {
    let commands: [OSOFlattenedPathCommand]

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

private enum OSOEmotionScleraLayout {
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

    static func origin(for eye: OSOEyeSide) -> CGPoint {
        eye == .left ? leftOrigin : rightOrigin
    }
}

private struct OSOEmotionScleraMask: View {

    let eye: OSOEyeSide

    var body: some View {
        let origin = OSOEmotionScleraLayout.origin(for: eye)
        let scaleX: CGFloat = eye == .left ? -1 : 1

        ZStack(alignment: .topLeading) {
            OSOFinalScleraShape()
                .fill(.white)
                .frame(
                    width: OSOEmotionScleraLayout.size.width,
                    height: OSOEmotionScleraLayout.size.height
                )
                .scaleEffect(x: scaleX, y: 1, anchor: .center)
                .position(
                    x: origin.x + (OSOEmotionScleraLayout.size.width / 2),
                    y: origin.y + (OSOEmotionScleraLayout.size.height / 2)
                )
        }
        .frame(width: 874, height: 402)
    }
}

private struct OSOPositiveBlinkCoverView: View {
    private enum Layout {
        static let eyes: [OSOEyeSide] = [.left, .right]
    }

    let progress: CGFloat
    let phase: OSOBlinkPresentationPhase

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Layout.eyes.indices, id: \.self) { index in
                let origin = OSOEmotionScleraLayout.origin(for: Layout.eyes[index])

                ZStack(alignment: .topLeading) {
                    OSOBlinkOverlay(
                        eye: Layout.eyes[index],
                        progress: progress,
                        phase: phase
                    )
                        .frame(
                            width: OSOEmotionScleraLayout.size.width,
                            height: OSOEmotionScleraLayout.size.height
                        )
                        .position(
                            x: origin.x + (OSOEmotionScleraLayout.size.width / 2),
                            y: origin.y + (OSOEmotionScleraLayout.size.height / 2)
                        )
                }
                .frame(width: 874, height: 402)
                .mask {
                    OSOEmotionScleraMask(eye: Layout.eyes[index])
                }
            }
        }
        .frame(width: 874, height: 402)
        .allowsHitTesting(false)
    }
}

private struct OSOPupilView: View {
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

private struct OSOFinalSmallHighlightsView: View {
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
            OSOFinalSmallHighlightShape(
                nodeSize: Layout.firstSize,
                relativeTransform: Layout.firstTransform
            )
                .fill(Color(red: 254 / 255, green: 254 / 255, blue: 254 / 255))
                .opacity(0.2)

            OSOFinalSmallHighlightShape(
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

private struct OSOFinalSparklesView: View {
    private enum ColorToken {
        static let star = Color(red: 1, green: 232 / 255, blue: 198 / 255)
        static let dot = Color(red: 1, green: 235 / 255, blue: 218 / 255)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            OSOSparkleShape()
                .fill(ColorToken.star)
                .canonicalFrame(
                    CGRect(
                        x: 13.71484375,
                        y: 0,
                        width: 82.296,
                        height: 96.012
                    )
                )

            OSOSparkleShape()
                .fill(ColorToken.star)
                .canonicalFrame(
                    CGRect(
                        x: 297.1796875,
                        y: 137.15966796875,
                        width: 45.720,
                        height: 50.292
                    )
                )

            OSOSparkleShape()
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
                .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 4.5719862))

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
                .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 4.5719862))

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
                .blur(radius: OSOFigmaLayerBlur.radius(figmaRadius: 4.5719862))
        }
    }
}

private struct OSOSmallHighlightsView: View {
    let color: Color

    var body: some View {
        ZStack {
            OSOSmallHighlightShape()
                .fill(color)
                .frame(width: 41.9526, height: 50.3431)
                .rotationEffect(.degrees(-111.25))
                .offset(x: -54, y: 47)

            OSOSmallHighlightShape()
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

private struct OSOSparklesView: View {
    let color: Color

    var body: some View {
        ZStack {
            OSOSparkleShape()
                .fill(color)
                .frame(width: 36.54, height: 42.63)
                .offset(x: 48, y: -40)

            OSOSparkleShape()
                .fill(color)
                .frame(width: 20.5, height: 23.91)
                .offset(x: 72, y: -5)

            OSOSparkleShape()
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
private struct OSOEmotionEyelidView: View {
    let placements: [OSOEyelidPlacement]
    let scleraFrames: [OSORotatedFrame]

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
                    OSOScleraShape()
                        .fill(.white)
                        .figmaFrame(scleraFrames[index])
                }
            }
        }
    }

    @ViewBuilder
    private func eyelidShape(for kind: OSOEyelidPlacement.Kind) -> some View {
        switch kind {
        case .smiling:
            OSOSmilingEyelidShape()
                .fill(.black)
        case .smilingOuter:
            OSOSmilingOuterEyelidShape()
                .fill(.black)
        case .disappointed:
            OSODisappointedEyelidShape()
                .fill(.black)
        case .angry:
            Rectangle()
                .fill(.black)
        }
    }
}
#endif

private struct OSOBlinkOverlay: View {
    let eye: OSOEyeSide
    let progress: CGFloat
    let phase: OSOBlinkPresentationPhase

    var body: some View {
        Group {
            switch phase {
            case .generalClosing, .generalOpening:
                ZStack {
                    OSOFigmaBlinkEyelidShape(
                        eye: eye,
                        layer: .upper,
                        progress: progress,
                        phase: phase
                    )
                    .fill(.black)

                    OSOFigmaBlinkEyelidShape(
                        eye: eye,
                        layer: .lower,
                        progress: progress,
                        phase: phase
                    )
                    .fill(.black)
                }

            case .transition:
                GeometryReader { proxy in
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(.black)
                            .frame(height: (proxy.size.height / 2) * progress)
                        Spacer(minLength: 0)
                        Rectangle()
                            .fill(.black)
                            .frame(height: (proxy.size.height / 2) * progress)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private extension View {
    func canonicalFrame(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }

}

private extension OSOEmotion {
    var accessibilityName: String {
        switch self {
        case .idle: "기본"
        case .greeting: "반가움"
        case .happy: "행복"
        case .surprised: "놀람"
        case .questioned: "궁금함"
        case .disappointed: "실망"
        case .angry: "화남"
        }
    }
}

#if DEBUG
private struct OSOEyesPreviewCanvas: View {
    let emotion: OSOEmotion

    var body: some View {
        ZStack {
            Color.black
            YangpacaEyesView(emotion: emotion)
        }
        .frame(width: 874, height: 402)
    }
}

#Preview("Idle Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .idle)
}

#Preview("Greeting Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .greeting)
}

#Preview("Happy Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .happy)
}

#Preview("Surprised Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .surprised)
}

#Preview("Questioned Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .questioned)
}

#Preview("Disappointed Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .disappointed)
}

#Preview("Angry Landscape Validation · 874×402") {
    OSOEyesPreviewCanvas(emotion: .angry)
}
#endif
