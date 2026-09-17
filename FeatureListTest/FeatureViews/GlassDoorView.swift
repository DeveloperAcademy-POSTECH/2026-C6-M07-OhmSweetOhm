import AVFoundation
import SceneKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 유리문 너머의 양파카를 지켜보다가 문을 열어 반겨주는 모습을 보는 화면입니다.
struct GlassDoorView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var voice = YangpacaVoicePlayer()
    @State private var sceneStartedAt = Date()
    @State private var doorOpenedAt: Date?
    @State private var doorOpenedObservationTime: TimeInterval?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            GeometryReader { proxy in
                let observationTime = max(0, timeline.date.timeIntervalSince(sceneStartedAt))
                let greetingTime = doorOpenedAt.map {
                    max(0, timeline.date.timeIntervalSince($0))
                }
                let openProgress = doorOpenProgress(at: timeline.date)
                let isFacePressed = doorOpenedAt == nil && facePressAmount(at: observationTime) > 0.68
                let isGreeting = greetingTime != nil
                let greetingProgress = greetingTime.map { smoothStep(min($0 / 1.05, 1)) } ?? 0
                let jumpLift = greetingTime == nil ? jumpLiftAmount(at: observationTime) : 0
                let characterPoint = characterPosition(
                    in: proxy.size,
                    observationTime: observationTime,
                    greetingTime: greetingTime
                )
                let characterWidth = min(
                    proxy.size.width * (isGreeting ? 1.0 : 0.66),
                    isGreeting ? 480 : 285
                )
                let characterHeight = min(
                    proxy.size.height * (isGreeting ? 0.84 : 0.54),
                    isGreeting ? 650 : 410
                )

                ZStack {
                    Color.white
                        .ignoresSafeArea()

                    indoorRoom
                        .opacity(Double(1 - openProgress))

                    Ellipse()
                        .fill(Color.black.opacity(isGreeting ? 0.12 : 0.16))
                        .frame(
                            width: isGreeting
                                ? 112 + greetingProgress * 92
                                : 112 * (1 - jumpLift * 0.34),
                            height: isGreeting ? 25 : 21
                        )
                        .position(
                            x: characterPoint.x,
                            y: proxy.size.height * (isGreeting ? 0.735 : 0.72)
                        )
                        .blur(radius: isGreeting ? 3.5 : 2.5)

                    YangpacaDoorSceneView(
                        observationTime: observationTime,
                        greetingTime: greetingTime,
                        openingObservationTime: doorOpenedObservationTime,
                        reduceMotion: reduceMotion
                    )
                    .frame(width: characterWidth, height: characterHeight)
                    .position(characterPoint)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        greetingTime == nil
                            ? "유리문 안에서 노는 3D 양파카"
                            : "기존 귀와 팔을 흔들며 빙글빙글 도는 3D 양파카"
                    )
                    .accessibilityHint("문이 열린 뒤 톡 누르거나 좌우로 문질러 쓰다듬을 수 있습니다")

                    GlassSingleDoor(
                        openProgress: openProgress,
                        proximityAmount: jumpLift,
                        facePressAmount: doorOpenedAt == nil ? facePressAmount(at: observationTime) : 0
                    ) {
                        openDoor()
                    }
                    .opacity(greetingTime == nil ? 1 : Double(max(0, 1 - openProgress * 1.18)))

                    if let greetingTime {
                        greetingCaption(at: greetingTime)
                    } else {
                        observationCaption(at: observationTime, isFacePressed: isFacePressed)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
            }
        }
        .background(Color.white)
        .navigationTitle("통창 너머 양파카")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            sceneStartedAt = Date()
            doorOpenedAt = nil
            doorOpenedObservationTime = nil
        }
        .onDisappear {
            voice.stop()
        }
        .accessibilityElement(children: .contain)
    }

    private var indoorRoom: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.94, green: 0.91, blue: 0.84),
                    Color(red: 0.84, green: 0.78, blue: 0.68)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                Spacer()
                Rectangle()
                    .fill(Color(red: 0.72, green: 0.63, blue: 0.52))
                    .frame(height: 150)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.white.opacity(0.35))
                            .frame(height: 2)
                    }
            }

            HStack {
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white.opacity(0.55))
                        .frame(width: 86, height: 10)
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.42))
                        .frame(width: 72, height: 9)
                }
                Spacer()
                Image(systemName: "leaf.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Color(red: 0.30, green: 0.47, blue: 0.29).opacity(0.65))
                    .padding(.trailing, 18)
            }
            .padding(.horizontal, 28)
            .offset(y: 72)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func characterPosition(
        in size: CGSize,
        observationTime: TimeInterval,
        greetingTime: TimeInterval?
    ) -> CGPoint {
        if let greetingTime {
            let run = smoothStep(min(greetingTime / 1.05, 1))
            let openingTime = doorOpenedObservationTime ?? observationTime
            let startPoint = closedCharacterPosition(in: size, at: openingTime)
            let landing = smoothStep(min(greetingTime / 0.32, 1))
            let runningSway = reduceMotion
                ? 0
                : CGFloat(sin(greetingTime * 19)) * size.width * 0.012 * (1 - run)
            let happyWaddle = reduceMotion
                ? 0
                : CGFloat(sin(greetingTime * 7.6)) * size.width * 0.035 * run
            let groundedY = startPoint.y + (size.height * 0.56 - startPoint.y) * landing
            let perspectiveGroundingOffset = (size.height * 0.50 - size.height * 0.56) * run
            return CGPoint(
                x: startPoint.x + (size.width / 2 - startPoint.x) * run + runningSway + happyWaddle,
                y: groundedY + perspectiveGroundingOffset
            )
        }

        return closedCharacterPosition(in: size, at: observationTime)
    }

    private func closedCharacterPosition(in size: CGSize, at time: TimeInterval) -> CGPoint {
        let phase = time.truncatingRemainder(dividingBy: 12)
        let jumpLift = jumpLiftAmount(at: time)
        let horizontalOffset: CGFloat
        if reduceMotion {
            horizontalOffset = 0
        } else {
            switch phase {
            case 0..<3.2:
                horizontalOffset = interpolate(-0.19, 0.18, progress: phase / 3.2) * size.width
            case 3.2..<6.4:
                horizontalOffset = interpolate(0.18, -0.13, progress: (phase - 3.2) / 3.2) * size.width
            case 6.4..<7.55:
                horizontalOffset = interpolate(-0.13, 0, progress: (phase - 6.4) / 1.15) * size.width
            case 7.55..<11.3:
                horizontalOffset = 0
            default:
                horizontalOffset = interpolate(0, -0.19, progress: (phase - 11.3) / 0.7) * size.width
            }
        }
        return CGPoint(
            x: size.width / 2 + horizontalOffset,
            y: size.height * (0.56 - 0.085 * jumpLift)
        )
    }

    private func jumpLiftAmount(at time: TimeInterval) -> CGFloat {
        let phase = time.truncatingRemainder(dividingBy: 12)
        if reduceMotion { return (7.75..<10.65).contains(phase) ? 0.58 : 0 }
        if phase < 6.9 || phase > 11.3 { return 0 }
        if phase < 7.75 { return smoothStep((phase - 6.9) / 0.85) }
        if phase < 10.65 { return 1 }
        return 1 - smoothStep((phase - 10.65) / 0.65)
    }

    private func interpolate(_ start: CGFloat, _ end: CGFloat, progress: Double) -> CGFloat {
        start + (end - start) * smoothStep(progress)
    }

    @ViewBuilder
    private func observationCaption(at time: TimeInterval, isFacePressed: Bool) -> some View {
        VStack {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                Text(isFacePressed ? "코앞까지 놀러 왔어요" : observationText(at: time))
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.black.opacity(0.72))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 14)

            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func greetingCaption(at time: TimeInterval) -> some View {
        VStack {
            Text(greetingText(at: time))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black.opacity(0.74))
                .padding(.horizontal, 15)
                .padding(.vertical, 9)
                .background(.thinMaterial, in: Capsule())
                .padding(.top, 14)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func greetingText(at time: TimeInterval) -> String {
        if time < 1.05 { return "문 여는 소리를 들었어요!" }
        if time < 2.4 { return "반가워! 반가워! 🤍" }
        return "양파카를 톡톡하거나 복복 문질러 보세요"
    }

    private func openDoor() {
        guard doorOpenedAt == nil else { return }
        let now = Date()
        doorOpenedObservationTime = max(0, now.timeIntervalSince(sceneStartedAt))
        withAnimation(.spring(response: 0.72, dampingFraction: 0.86)) {
            doorOpenedAt = now
        }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
        voice.start()
    }

    private func observationText(at time: TimeInterval) -> String {
        switch time.truncatingRemainder(dividingBy: 12) {
        case 0..<6.9: "양파카가 방 안을 총총 걸어 다녀요"
        case 6.9..<8.15: "유리문 앞으로 달려와 점프해요"
        default: "양파카가 유리문에 얼굴을 꾸욱 눌러요"
        }
    }

    private func facePressAmount(at time: TimeInterval) -> CGFloat {
        let phase = time.truncatingRemainder(dividingBy: 12)
        if reduceMotion { return (8.15..<10.55).contains(phase) ? 1 : 0 }
        if phase < 7.55 || phase > 11.25 { return 0 }
        if phase < 8.15 { return smoothStep((phase - 7.55) / 0.60) }
        if phase < 10.55 { return 1 }
        return 1 - smoothStep((phase - 10.55) / 0.70)
    }

    private func doorOpenProgress(at date: Date) -> CGFloat {
        guard let doorOpenedAt else { return 0 }
        return smoothStep(min(max(date.timeIntervalSince(doorOpenedAt) / 0.9, 0), 1))
    }

    private func smoothStep(_ value: Double) -> CGFloat {
        let x = min(max(value, 0), 1)
        return CGFloat(x * x * (3 - 2 * x))
    }
}

private struct GlassSingleDoor: View {
    let openProgress: CGFloat
    let proximityAmount: CGFloat
    let facePressAmount: CGFloat
    let onOpen: () -> Void

    var body: some View {
        GeometryReader { _ in
            ZStack {
                glassPanel
                    .padding(8)
                    .rotation3DEffect(
                        .degrees(-96 * Double(openProgress)),
                        axis: (x: 0, y: 1, z: 0),
                        anchor: .leading,
                        perspective: 0.55
                    )
                    .opacity(Double(max(0, 1 - openProgress * 1.08)))

                Rectangle()
                    .stroke(Color.black.opacity(0.84), lineWidth: 9)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var glassPanel: some View {
        ZStack(alignment: .trailing) {
            Rectangle()
                .fill(.thickMaterial)
                .opacity(0.94)
                .mask(localizedClarityMask)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            Rectangle()
                .fill(Color(red: 0.72, green: 0.90, blue: 0.96).opacity(0.30))
                .overlay {
                    LinearGradient(
                        colors: [
                            .white.opacity(0.20),
                            .white.opacity(0.04),
                            .white.opacity(0.11)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .overlay {
                    Rectangle()
                        .stroke(Color.black.opacity(0.72), lineWidth: 5)
                }
                .mask(localizedClarityMask)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            if facePressAmount > 0.1 {
                glassSmudges
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .opacity(Double(facePressAmount) * 0.58)
                    .scaleEffect(0.86 + facePressAmount * 0.14)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            Button(action: onOpen) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(white: 0.43), Color(white: 0.15)],
                                center: .topLeading,
                                startRadius: 2,
                                endRadius: 34
                            )
                        )
                    Circle()
                        .stroke(Color.white.opacity(0.38), lineWidth: 2)
                        .padding(3)
                    Circle()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 13, height: 13)
                        .offset(x: -10, y: -10)
                }
                .frame(width: 58, height: 58)
                .shadow(color: .black.opacity(0.30), radius: 5, y: 3)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(openProgress > 0.01)
            .opacity(Double(1 - min(openProgress * 3, 1)))
            .padding(.trailing, 22)
            .accessibilityLabel("원형 문손잡이")
            .accessibilityHint("두 번 탭하여 유리문 열기")
        }
    }

    private var localizedClarityMask: some View {
        Canvas { context, size in
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(.white)
            )

            context.blendMode = .destinationOut

            if proximityAmount > 0.01 {
                let bodyCenter = CGPoint(x: size.width / 2, y: size.height * 0.48)
                let bodyWidth = min(size.width * 0.62, 245)
                let bodyHeight = min(size.height * 0.50, 365)
                let bodyRect = CGRect(
                    x: bodyCenter.x - bodyWidth / 2,
                    y: bodyCenter.y - bodyHeight / 2,
                    width: bodyWidth,
                    height: bodyHeight
                )
                context.fill(
                    Path(ellipseIn: bodyRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            .white.opacity(Double(proximityAmount) * 0.36),
                            .white.opacity(Double(proximityAmount) * 0.20),
                            .clear
                        ]),
                        center: bodyCenter,
                        startRadius: 0,
                        endRadius: bodyWidth / 2
                    )
                )
            }

            if facePressAmount > 0.01 {
                let faceCenter = CGPoint(x: size.width / 2, y: size.height * 0.40)
                let faceWidth = min(size.width * 0.46, 178)
                let faceHeight = min(size.height * 0.17, 126)
                let faceRect = CGRect(
                    x: faceCenter.x - faceWidth / 2,
                    y: faceCenter.y - faceHeight / 2,
                    width: faceWidth,
                    height: faceHeight
                )
                context.fill(
                    Path(ellipseIn: faceRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            .white.opacity(Double(facePressAmount) * 0.88),
                            .white.opacity(Double(facePressAmount) * 0.64),
                            .clear
                        ]),
                        center: faceCenter,
                        startRadius: 0,
                        endRadius: faceWidth / 2
                    )
                )
            }
        }
    }

    private var glassSmudges: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { direction in
                Ellipse()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 25, height: 17)
                    .offset(x: CGFloat(direction) * 35, y: 35)
            }
        }
        .blur(radius: 2.2)
        .offset(x: -4, y: -58)
    }
}

private struct YangpacaDoorSceneView: UIViewRepresentable {
    let observationTime: TimeInterval
    let greetingTime: TimeInterval?
    let openingObservationTime: TimeInterval?
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        context.coordinator.makeView()
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.update(
            observationTime: observationTime,
            greetingTime: greetingTime,
            openingObservationTime: openingObservationTime,
            reduceMotion: reduceMotion,
            allowsInteraction: greetingTime.map { $0 >= 1.0 } ?? false
        )
    }

    final class Coordinator {
        private let scene = SCNScene()
        private let motionRoot = SCNNode()
        private let cameraNode = SCNNode()
        private var faceSquishPivot: SCNNode?
        private var parts: [String: SCNNode] = [:]
        private var restTransforms: [String: simd_float4x4] = [:]
        private var modelLoaded = false
        private var allowsInteraction = false
        private var tapStartedAt: TimeInterval?
        private var tapDirection: Float = 1
        private var isRubbing = false
        private var rubTranslation: Float = 0
        private var lastRubHapticTranslation: CGFloat = 0

        init() {
            configureScene()
        }

        func makeView() -> SCNView {
            let view = SCNView(frame: .zero)
            view.scene = scene
            view.backgroundColor = .clear
            view.isOpaque = false
            view.antialiasingMode = .multisampling4X
            view.preferredFramesPerSecond = 30
            view.allowsCameraControl = false
            view.autoenablesDefaultLighting = false
            view.isUserInteractionEnabled = true

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            tap.numberOfTapsRequired = 1
            view.addGestureRecognizer(tap)

            let rub = UIPanGestureRecognizer(target: self, action: #selector(handleRub(_:)))
            rub.minimumNumberOfTouches = 1
            rub.maximumNumberOfTouches = 1
            view.addGestureRecognizer(rub)

            return view
        }

        func update(
            observationTime: TimeInterval,
            greetingTime: TimeInterval?,
            openingObservationTime: TimeInterval?,
            reduceMotion: Bool,
            allowsInteraction: Bool
        ) {
            guard modelLoaded else { return }
            self.allowsInteraction = allowsInteraction
            if !allowsInteraction {
                isRubbing = false
                rubTranslation = 0
            }

            let pose = animationPose(
                observationTime: observationTime,
                greetingTime: greetingTime,
                openingObservationTime: openingObservationTime,
                reduceMotion: reduceMotion
            )

            SCNTransaction.begin()
            SCNTransaction.disableActions = true

            let interaction = interactionPose(reduceMotion: reduceMotion)
            let approachProgress = greetingTime.map { smoothStep(min($0 / 1.05, 1)) } ?? 0
            cameraNode.camera?.fieldOfView = 35
            let cameraTargetY = 0.69 - Float(approachProgress) * 0.34
            cameraNode.look(
                at: SCNVector3(0, cameraTargetY, Float(pose.depth))
            )

            motionRoot.simdScale = SIMD3<Float>(
                Float(pose.scaleX) * interaction.horizontalScale,
                Float(pose.scaleY) * interaction.verticalScale,
                Float(pose.scaleX)
            )
            motionRoot.simdPosition = SIMD3<Float>(0, Float(pose.bob), Float(pose.depth))
            let yaw = simd_quatf(
                angle: Float(pose.spinAngle),
                axis: SIMD3<Float>(0, 1, 0)
            )
            let affectionateLean = simd_quatf(
                angle: Float(pose.bodyLean) + interaction.bodyLean,
                axis: SIMD3<Float>(0, 0, 1)
            )
            motionRoot.simdOrientation = yaw * affectionateLean

            rotatePart(named: "Ear_L", angle: pose.leftEarAngle + interaction.leftEarAngle)
            rotatePart(named: "Ear_R", angle: pose.rightEarAngle + interaction.rightEarAngle)
            rotatePart(named: "Arm_L", angle: pose.leftArmAngle + interaction.leftArmAngle)
            rotatePart(named: "Arm_R", angle: pose.rightArmAngle + interaction.rightArmAngle)
            rotatePart(named: "Foot_L", angle: pose.leftFootAngle)
            rotatePart(named: "Foot_R", angle: pose.rightFootAngle)

            faceSquishPivot?.simdScale = SIMD3<Float>(
                1 + Float(pose.facePress) * 0.18,
                1,
                1 - Float(pose.facePress) * 0.16
            )
            updateEyes(
                blinkAmount: max(pose.blinkAmount, CGFloat(interaction.happyBlink)),
                sparkleAmount: min(1, pose.sparkleAmount + CGFloat(interaction.sparkleBoost))
            )

            SCNTransaction.commit()
        }

        @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
            guard allowsInteraction,
                  let view = gesture.view as? SCNView,
                  gesture.state == .ended else { return }

            let location = gesture.location(in: view)
            guard !view.hitTest(location, options: [.boundingBoxOnly: true]).isEmpty else { return }

            tapStartedAt = ProcessInfo.processInfo.systemUptime
            tapDirection = location.x < view.bounds.midX ? -1 : 1
            let feedback = UIImpactFeedbackGenerator(style: .soft)
            feedback.prepare()
            feedback.impactOccurred(intensity: 0.72)
        }

        @objc private func handleRub(_ gesture: UIPanGestureRecognizer) {
            guard allowsInteraction, let view = gesture.view as? SCNView else { return }

            switch gesture.state {
            case .began:
                let location = gesture.location(in: view)
                guard !view.hitTest(location, options: [.boundingBoxOnly: true]).isEmpty else { return }
                isRubbing = true
                rubTranslation = 0
                lastRubHapticTranslation = 0
            case .changed where isRubbing:
                let translation = gesture.translation(in: view).x
                rubTranslation = Float(min(max(translation / max(view.bounds.width * 0.34, 1), -1), 1))
                if abs(translation - lastRubHapticTranslation) >= 26 {
                    lastRubHapticTranslation = translation
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.38)
                }
            case .ended, .cancelled, .failed:
                isRubbing = false
                rubTranslation = 0
            default:
                break
            }
        }

        private func interactionPose(reduceMotion: Bool) -> YangpacaInteractionPose {
            let now = ProcessInfo.processInfo.systemUptime
            let tapPulse: Float
            if let tapStartedAt {
                let elapsed = now - tapStartedAt
                if elapsed <= 0.48 {
                    tapPulse = Float(sin(.pi * elapsed / 0.48))
                } else {
                    self.tapStartedAt = nil
                    tapPulse = 0
                }
            } else {
                tapPulse = 0
            }

            let motionFactor: Float = reduceMotion ? 0.38 : 1
            let rubAmount = isRubbing ? min(abs(rubTranslation) + 0.32, 1) : 0
            let rubWave = isRubbing ? Float(sin(now * 13.0)) * rubAmount : 0
            let lean = (rubTranslation * 0.20 + tapDirection * tapPulse * 0.09) * motionFactor

            return YangpacaInteractionPose(
                horizontalScale: 1 + tapPulse * 0.045 * motionFactor,
                verticalScale: 1 - tapPulse * 0.055 * motionFactor,
                bodyLean: lean,
                leftEarAngle: Double((-rubAmount * 0.14 + rubWave * 0.14) * motionFactor),
                rightEarAngle: Double((rubAmount * 0.14 - rubWave * 0.14) * motionFactor),
                leftArmAngle: Double((rubWave * 0.32 - tapPulse * 0.20) * motionFactor),
                rightArmAngle: Double((-rubWave * 0.32 + tapPulse * 0.20) * motionFactor),
                happyBlink: max(tapPulse * 0.72, rubAmount * 0.88),
                sparkleBoost: max(tapPulse, rubAmount)
            )
        }

        private func configureScene() {
            scene.background.contents = UIColor.clear
            scene.rootNode.addChildNode(motionRoot)

            cameraNode.camera = SCNCamera()
            cameraNode.camera?.fieldOfView = 35
            cameraNode.camera?.wantsHDR = false
            cameraNode.camera?.wantsExposureAdaptation = false
            cameraNode.position = SCNVector3(0, 0.69, 3.25)
            cameraNode.look(at: SCNVector3(0, 0.69, 0))
            scene.rootNode.addChildNode(cameraNode)

            let keyLight = SCNNode()
            keyLight.light = SCNLight()
            keyLight.light?.type = .omni
            keyLight.light?.intensity = 560
            keyLight.light?.color = UIColor(white: 0.88, alpha: 1)
            keyLight.position = SCNVector3(-2.2, 3.2, 4.0)
            scene.rootNode.addChildNode(keyLight)

            let fillLight = SCNNode()
            fillLight.light = SCNLight()
            fillLight.light?.type = .ambient
            fillLight.light?.intensity = 110
            fillLight.light?.color = UIColor(white: 0.78, alpha: 1)
            scene.rootNode.addChildNode(fillLight)

            guard let url = Bundle.main.url(forResource: "Sheep", withExtension: "usdz"),
                  let loadedScene = try? SCNScene(url: url),
                  let sheep = loadedScene.rootNode.childNode(withName: "Sheep", recursively: true) else {
                return
            }

            sheep.removeFromParentNode()
            let centeredModel = SCNNode()
            centeredModel.addChildNode(sheep)
            installFaceSquishPivot(in: sheep)
            captureAnimatedParts(in: sheep)

            let bounds = centeredModel.boundingBox
            let height = max(bounds.max.y - bounds.min.y, 0.001)
            let centerX = (bounds.min.x + bounds.max.x) / 2
            let centerZ = (bounds.min.z + bounds.max.z) / 2
            centeredModel.position = SCNVector3(-centerX, -bounds.min.y, -centerZ)
            let normalization = Float(1.42) / height
            centeredModel.scale = SCNVector3(normalization, normalization, normalization)
            motionRoot.addChildNode(centeredModel)
            modelLoaded = true
        }

        private func installFaceSquishPivot(in sheep: SCNNode) {
            guard let root = sheep.childNode(withName: "Sheep_ROOT", recursively: true) else { return }
            let pivot = SCNNode()
            pivot.name = "DoorFaceSquishPivot"
            pivot.position = SCNVector3(0, 0, 4.0)
            root.addChildNode(pivot)

            for name in ["Face", "Eye_L", "Eye_R", "Nose", "Mouth"] {
                guard let node = root.childNode(withName: name, recursively: false) else { continue }
                let originalPosition = node.position
                node.removeFromParentNode()
                pivot.addChildNode(node)
                node.position = SCNVector3(
                    originalPosition.x - pivot.position.x,
                    originalPosition.y - pivot.position.y,
                    originalPosition.z - pivot.position.z
                )
            }
            faceSquishPivot = pivot
        }

        private func captureAnimatedParts(in sheep: SCNNode) {
            for name in ["Arm_L", "Arm_R", "Ear_L", "Ear_R", "Foot_L", "Foot_R", "Eye_L", "Eye_R"] {
                guard let node = sheep.childNode(withName: name, recursively: true) else { continue }
                parts[name] = node
                restTransforms[name] = node.simdTransform
            }
        }

        private func rotatePart(named name: String, angle: Double) {
            guard let node = parts[name], let rest = restTransforms[name] else { return }
            node.simdTransform = rest
            node.simdOrientation *= simd_quatf(
                angle: Float(angle),
                axis: SIMD3<Float>(0, 1, 0)
            )
        }

        private func updateEyes(blinkAmount: CGFloat, sparkleAmount: CGFloat) {
            for name in ["Eye_L", "Eye_R"] {
                guard let eye = parts[name], let rest = restTransforms[name] else { continue }
                eye.simdTransform = rest
                let baseScale = eye.simdScale
                let sparkle = 1 + Float(sparkleAmount) * 0.09
                eye.simdScale = SIMD3<Float>(
                    baseScale.x * sparkle,
                    baseScale.y,
                    baseScale.z * max(0.07, 1 - Float(blinkAmount)) * sparkle
                )
            }
        }

        private func animationPose(
            observationTime: TimeInterval,
            greetingTime: TimeInterval?,
            openingObservationTime: TimeInterval?,
            reduceMotion: Bool
        ) -> YangpacaScenePose {
            guard let greetingTime else {
                let phase = observationTime.truncatingRemainder(dividingBy: 12)
                let press = facePressAmount(at: observationTime, reduceMotion: reduceMotion)
                let jumpLift = jumpLiftAmount(at: observationTime, reduceMotion: reduceMotion)
                let energy = reduceMotion ? 0.2 : 1.0
                let isWalking = phase < 6.9 || phase >= 11.3
                let step = isWalking ? sin(observationTime * 8.2) * energy : 0
                let walkingTurn: Double
                switch phase {
                case 0..<3.2: walkingTurn = -0.12 * energy
                case 3.2..<6.4: walkingTurn = 0.12 * energy
                case 11.3...: walkingTurn = 0.12 * energy
                default: walkingTurn = 0
                }
                return YangpacaScenePose(
                    scaleX: 0.72 + jumpLift * 0.25 + press * 0.13,
                    scaleY: 0.72 + jumpLift * 0.22 + press * 0.10,
                    depth: 0,
                    bob: isWalking ? CGFloat(abs(step)) * 0.022 : 0,
                    spinAngle: walkingTurn,
                    bodyLean: isWalking ? step * 0.045 : 0,
                    leftEarAngle: isWalking ? step * 0.10 : sin(observationTime * 4.2) * 0.07 * energy,
                    rightEarAngle: isWalking ? -step * 0.10 : -sin(observationTime * 4.2) * 0.07 * energy,
                    leftArmAngle: isWalking ? -step * 0.24 : sin(observationTime * 2.8) * 0.12 * energy,
                    rightArmAngle: isWalking ? step * 0.24 : -sin(observationTime * 2.5) * 0.12 * energy,
                    leftFootAngle: isWalking ? step * 0.42 : -Double(jumpLift) * 0.12,
                    rightFootAngle: isWalking ? -step * 0.42 : Double(jumpLift) * 0.12,
                    blinkAmount: press,
                    facePress: press,
                    sparkleAmount: 0
                )
            }

            let runProgress = smoothStep(min(greetingTime / 1.05, 1))
            let celebrationTime = max(0, greetingTime - 1.05)
            let actionTime = greetingTime
            let energy = reduceMotion ? 0.25 : 1.0
            let spinPhase = celebrationTime.truncatingRemainder(dividingBy: 3.8)
            let spinProgress = smoothStep(min(max((spinPhase - 1.45) / 0.72, 0), 1))
            let blinkPhase = celebrationTime.truncatingRemainder(dividingBy: 3.15)
            let blink = blinkPhase < 0.13 ? sin(.pi * blinkPhase / 0.13) : 0
            let sparkle = 0.5 + 0.5 * sin(actionTime * 7.2)
            let openingScale: CGFloat
            if let openingObservationTime {
                let openingPress = facePressAmount(at: openingObservationTime, reduceMotion: reduceMotion)
                let openingJump = jumpLiftAmount(at: openingObservationTime, reduceMotion: reduceMotion)
                openingScale = (0.72 + openingJump * 0.25 + openingPress * 0.13) * 0.625
            } else {
                openingScale = 0.45
            }
            let settledScale = openingScale + (0.45 - openingScale) * smoothStep(min(greetingTime / 0.32, 1))
            let runningStep = sin(actionTime * 19) * energy
            let happyWaddle = sin(actionTime * 7.6) * energy
            let step = runProgress < 1 ? runningStep : happyWaddle

            return YangpacaScenePose(
                scaleX: settledScale,
                scaleY: settledScale * (1 + CGFloat(sin(actionTime * 13.5)) * 0.045 * CGFloat(energy)),
                depth: runProgress * (reduceMotion ? 0.72 : 1.38),
                bob: runProgress < 1 ? CGFloat(abs(runningStep)) * 0.018 : 0,
                spinAngle: reduceMotion ? 0 : 2 * .pi * Double(spinProgress),
                bodyLean: step * (runProgress < 1 ? 0.11 : 0.14),
                leftEarAngle: sin(actionTime * 16.5) * 0.48 * energy,
                rightEarAngle: -sin(actionTime * 16.5 + 0.48) * 0.48 * energy,
                leftArmAngle: -0.30 + sin(actionTime * 17.5) * 0.76 * energy,
                rightArmAngle: 0.30 - sin(actionTime * 17.5 + 0.68) * 0.76 * energy,
                leftFootAngle: step * (runProgress < 1 ? 0.52 : 0.28),
                rightFootAngle: -step * (runProgress < 1 ? 0.52 : 0.28),
                blinkAmount: CGFloat(blink),
                facePress: 0,
                sparkleAmount: CGFloat(sparkle)
            )
        }

        private func facePressAmount(at time: TimeInterval, reduceMotion: Bool) -> CGFloat {
            let phase = time.truncatingRemainder(dividingBy: 12)
            if reduceMotion { return (8.15..<10.55).contains(phase) ? 1 : 0 }
            if phase < 7.55 || phase > 11.25 { return 0 }
            if phase < 8.15 { return smoothStep((phase - 7.55) / 0.60) }
            if phase < 10.55 { return 1 }
            return 1 - smoothStep((phase - 10.55) / 0.70)
        }

        private func jumpLiftAmount(at time: TimeInterval, reduceMotion: Bool) -> CGFloat {
            let phase = time.truncatingRemainder(dividingBy: 12)
            if reduceMotion { return (7.75..<10.65).contains(phase) ? 0.58 : 0 }
            if phase < 6.9 || phase > 11.3 { return 0 }
            if phase < 7.75 { return smoothStep((phase - 6.9) / 0.85) }
            if phase < 10.65 { return 1 }
            return 1 - smoothStep((phase - 10.65) / 0.65)
        }

        private func smoothStep(_ value: Double) -> CGFloat {
            let x = min(max(value, 0), 1)
            return CGFloat(x * x * (3 - 2 * x))
        }
    }
}

private struct YangpacaScenePose {
    let scaleX: CGFloat
    let scaleY: CGFloat
    let depth: CGFloat
    let bob: CGFloat
    let spinAngle: Double
    let bodyLean: Double
    let leftEarAngle: Double
    let rightEarAngle: Double
    let leftArmAngle: Double
    let rightArmAngle: Double
    let leftFootAngle: Double
    let rightFootAngle: Double
    let blinkAmount: CGFloat
    let facePress: CGFloat
    let sparkleAmount: CGFloat
}

private struct YangpacaInteractionPose {
    let horizontalScale: Float
    let verticalScale: Float
    let bodyLean: Float
    let leftEarAngle: Double
    let rightEarAngle: Double
    let leftArmAngle: Double
    let rightArmAngle: Double
    let happyBlink: Float
    let sparkleBoost: Float
}

/// 별도 음원 파일 없이 짧은 양파카 울음음을 합성하고, 화면이 열려 있는 동안 반복합니다.
@MainActor
private final class YangpacaVoicePlayer: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private var voiceBuffer: AVAudioPCMBuffer?
    private var timer: Timer?

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        voiceBuffer = makeVoiceBuffer(format: format)
    }

    func start() {
        stop()
        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            #endif
            try engine.start()
            playOnce()
            timer = Timer.scheduledTimer(withTimeInterval: 1.15, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.playOnce() }
            }
        } catch {
            // 소리를 낼 수 없는 환경에서도 시각적 반김은 그대로 이어집니다.
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player.stop()
        engine.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private func playOnce() {
        guard let voiceBuffer else { return }
        if !engine.isRunning {
            try? engine.start()
        }
        player.scheduleBuffer(voiceBuffer, at: nil, options: .interrupts)
        player.play()
    }

    private func makeVoiceBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 0.82
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = frameCount
        var phase = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            let progress = time / duration
            let attack = min(1, time / 0.035)
            let release = min(1, (duration - time) / 0.16)
            let envelope = attack * release
            let pitch = 255 + 72 * sin(.pi * progress) + 18 * sin(2 * .pi * 8.5 * time)
            phase += 2 * .pi * pitch / sampleRate
            let warmTone = sin(phase) + 0.28 * sin(phase * 2.01)
            let chirp = 0.12 * sin(2 * .pi * (640 + 130 * progress) * time)
            samples[frame] = Float(envelope * (0.34 * warmTone + chirp))
        }
        return buffer
    }
}
