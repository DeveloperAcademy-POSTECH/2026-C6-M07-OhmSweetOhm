// PersonTrackingController.swift
// 하나의 전면 카메라 스트림에서 얼굴 위치와 손동작을 감지합니다.
// 얼굴은 시선 목표에, 손은 제스처 콜백에 사용하며 화면 주사율에 맞춰 눈동자 위치를 갱신합니다.
// 카메라 처리는 별도 실행 큐에서 하고 화면 상태는 @MainActor에서 바꿉니다. generation 검사로 종료한 촬영의 결과를 무시합니다.
// 중앙 보정값은 UserDefaults에 저장됩니다.

import AVFoundation
import CoreImage
import Combine
import SwiftUI
import Vision
import UIKit

/// One camera stream: face position drives gaze; hands only feed gesture callbacks.
@MainActor
final class PersonTrackingController: ObservableObject {
    @Published private(set) var gazeOffset: CGSize = .zero
    @Published private(set) var gazePhase: GazeMotion.Phase = .searching
    @Published private(set) var cameraMessage: String?
    @Published private(set) var trackingStatus = "얼굴 찾는 중"
    @Published private(set) var reflectionFrame: CGImage?
    @Published private(set) var cameraReady = false
    private var reflectionEnabled = false

    private var onMemoryPhoto: (@MainActor (Data) -> Void)?
    private var capture: PersonCapture?
    private var generation = 0
    private var lastFaceTime: TimeInterval?
    @Published private(set) var canCalibrate = false
    private var motion = GazeMotion()
    var allowsAutonomousMotion = true
    private var latestFaceCenter: CGPoint?
    private var neutralCenter = CGPoint(x: 0.5, y: 0.5)
    private var displayLink: CADisplayLink?
    private var lastBudgetUpdate: TimeInterval = -.infinity
    private var onHandSample: (@MainActor (CGPoint?, TimeInterval) -> Void)?
    private var onRaisedHandsSample: (@MainActor ([HandTrackingTarget.Candidate], CGPoint?, TimeInterval) -> Void)?
    private var onFistSample: (@MainActor (HandTrackingTarget.Candidate?, TimeInterval) -> Void)?
    var cameraCoverageSensitivity: CameraCoverageSensitivity = .standard {
        didSet { capture?.setCameraCoverageSensitivity(cameraCoverageSensitivity) }
    }
    private var onCameraCovered: (@MainActor (TimeInterval) -> Void)?
    private var onTrackingReset: (@MainActor () -> Void)?

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "personGazeNeutralX") != nil,
           defaults.object(forKey: "personGazeNeutralY") != nil {
            let x = defaults.double(forKey: "personGazeNeutralX")
            let y = defaults.double(forKey: "personGazeNeutralY")
            if (0...1).contains(x), (0...1).contains(y) {
                neutralCenter = CGPoint(x: x, y: y)
            }
        }
    }

    func calibrateNeutralCenter() {
        guard canCalibrate, let latestFaceCenter else { return }
        neutralCenter = latestFaceCenter
        UserDefaults.standard.set(neutralCenter.x, forKey: "personGazeNeutralX")
        UserDefaults.standard.set(neutralCenter.y, forKey: "personGazeNeutralY")
        motion.reset()
        motion.receive(.zero, at: ProcessInfo.processInfo.systemUptime)
    }

    func start(
        onHandSample: @escaping @MainActor (CGPoint?, TimeInterval) -> Void = { _, _ in },
        onFistSample: @escaping @MainActor (HandTrackingTarget.Candidate?, TimeInterval) -> Void = { _, _ in },
        onRaisedHandsSample: @escaping @MainActor ([HandTrackingTarget.Candidate], CGPoint?, TimeInterval) -> Void = { _, _, _ in },
        onCameraCovered: @escaping @MainActor (TimeInterval) -> Void = { _ in },
        onTrackingReset: @escaping @MainActor () -> Void = {}
    ) async {
        stop()
        self.onHandSample = onHandSample
        self.onFistSample = onFistSample
        self.onRaisedHandsSample = onRaisedHandsSample
        self.onTrackingReset = onTrackingReset
        self.onCameraCovered = onCameraCovered
        let token = generation
        cameraMessage = nil
        trackingStatus = "얼굴 찾는 중"

        // Presence does not depend on camera permission or camera availability.
        let target = GazeDisplayLinkTarget(controller: self)
        let link = CADisplayLink(target: target, selector: #selector(GazeDisplayLinkTarget.tick(_:)))
        let process = ProcessInfo.processInfo
        let budget = InteractionWorkloadBudget(thermal: process.thermalState, lowPower: process.isLowPowerModeEnabled)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: budget.gazeFPS, preferred: budget.gazeFPS)
        link.add(to: .main, forMode: .common)
        displayLink = link

        let authorized: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
        case .notDetermined:
            authorized = await AVCaptureDevice.requestAccess(for: .video)
        default:
            authorized = false
        }
        guard generation == token, !Task.isCancelled else { return }
        guard authorized else {
            cameraMessage = "사람 따라보기를 사용하려면 설정에서 카메라 접근을 허용해주세요"
            return
        }

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            cameraMessage = "전면 카메라를 사용할 수 없어요"
            return
        }
        let rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        let capture = PersonCapture(camera: camera, rotationCoordinator: rotationCoordinator) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                switch event {
                case .ready:
                    self.cameraReady = true
                case let .reflection(frame):
                    if self.reflectionEnabled { self.reflectionFrame = frame }
                case let .sample(faceCenter, hand, hands):
                    let now = ProcessInfo.processInfo.systemUptime
                    let center = faceCenter
                    // Closed-fist motion belongs to Angry, not greeting waves.
                    self.onHandSample?(hand?.isFist == true ? nil : (hand?.wavePoint ?? hand?.center), now)
                    self.onRaisedHandsSample?(hands, faceCenter, now)
                    self.onFistSample?(hand, now)
                    guard let center else { return }
                    self.lastFaceTime = ProcessInfo.processInfo.systemUptime
                    let target = PersonTrackingTarget.gazeOffset(for: center, neutralCenter: self.neutralCenter)
                    self.latestFaceCenter = center
                    if !self.canCalibrate { self.canCalibrate = true }
                    self.motion.receive(target, at: ProcessInfo.processInfo.systemUptime)
                    if self.cameraMessage != nil { self.cameraMessage = nil }
                case let .memoryPhoto(data):
                    let completion = self.onMemoryPhoto
                    self.onMemoryPhoto = nil
                    completion?(data)
                case .cameraCovered:
                    self.onCameraCovered?(ProcessInfo.processInfo.systemUptime)
                case .orientationChanged:
                    self.onTrackingReset?()
                    self.lastFaceTime = nil
                    self.trackingStatus = "얼굴 찾는 중"
                    self.latestFaceCenter = nil
                    self.canCalibrate = false
                    self.motion.reset()
                    self.gazePhase = .searching
                    self.gazeOffset = .zero
                case .unavailable:
                    self.cameraReady = false
                    self.reflectionFrame = nil
                    self.onTrackingReset?()
                    self.cameraMessage = "지금은 카메라를 사용할 수 없어 사람 따라보기가 쉬고 있어요"
                    self.lastFaceTime = nil
                    self.trackingStatus = "얼굴 찾는 중"
                    self.latestFaceCenter = nil
                    self.canCalibrate = false
                    self.motion.reset()
                    self.gazePhase = .searching
                    self.gazeOffset = .zero
                }
            }
        }
        self.capture = capture
        capture.setCameraCoverageSensitivity(cameraCoverageSensitivity)
        capture.start()

    }

    fileprivate func renderGaze() {
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastBudgetUpdate >= 1 {
            lastBudgetUpdate = now
            let process = ProcessInfo.processInfo
            let budget = InteractionWorkloadBudget(thermal: process.thermalState, lowPower: process.isLowPowerModeEnabled)
            displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: budget.gazeFPS, preferred: budget.gazeFPS)
        }
        let offset = motion.advance(to: now, allowsAutonomousMotion: allowsAutonomousMotion)
        if gazeOffset != offset {
            let transaction = Transaction(animation: nil)
            withTransaction(transaction) { gazeOffset = offset }
        }
        if gazePhase != motion.phase { gazePhase = motion.phase }
        let canCalibrate = lastFaceTime.map { now - $0 < 0.25 } ?? false
        if self.canCalibrate != canCalibrate { self.canCalibrate = canCalibrate }
        let status: String
        switch motion.phase {
        case .acquiring: status = "얼굴 발견 · 시선 맞추는 중"
        case .pursuing: status = "사람을 따라보는 중"
        case .fixating: status = "얼굴을 바라보는 중"
        case .holding: status = "마지막 얼굴 위치를 바라보는 중"
        case .returning: status = "중앙으로 돌아오는 중"
        case .searching: status = "얼굴 찾는 중"
        }
        if trackingStatus != status { trackingStatus = status }
    }

    var canCaptureMemoryPhoto: Bool { cameraReady && capture != nil && cameraMessage == nil }

    func setReflectionEnabled(_ enabled: Bool) {
        reflectionEnabled = enabled
        if !enabled { reflectionFrame = nil }
        capture?.setReflectionEnabled(enabled)
    }

    func captureMemoryPhoto(before deadline: TimeInterval, onPhoto: @escaping @MainActor (Data) -> Void) {
        guard let capture else { return }
        onMemoryPhoto = onPhoto
        capture.requestMemoryPhoto(before: deadline)
    }

    func stop() {
        onMemoryPhoto = nil
        onHandSample = nil
        onFistSample = nil
        onRaisedHandsSample = nil
        onTrackingReset = nil
        onCameraCovered = nil
        generation += 1
        displayLink?.invalidate()
        displayLink = nil
        capture?.stop()
        capture = nil
        cameraReady = false
        reflectionEnabled = false
        reflectionFrame = nil
        lastFaceTime = nil
        latestFaceCenter = nil
        canCalibrate = false
        motion.reset()
        gazePhase = .searching
        gazeOffset = .zero
    }
}

@MainActor
private final class GazeDisplayLinkTarget: NSObject {
    private weak var controller: PersonTrackingController?

    init(controller: PersonTrackingController) {
        self.controller = controller
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let controller else {
            link.invalidate()
            return
        }
        controller.renderGaze()
    }
}

/// Session configuration and Vision work stay on one serial queue, away from UI.
nonisolated private final class PersonCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Event: Sendable {
        case sample(face: CGPoint?, hand: HandTrackingTarget.Candidate?, hands: [HandTrackingTarget.Candidate])
        case orientationChanged
        case ready
        case reflection(CGImage)
        case cameraCovered
        case memoryPhoto(Data)
        case unavailable
    }

    private let queue = DispatchQueue(label: "com.ohmsweetohm.person-tracking", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let photoContext = CIContext(options: [.cacheIntermediates: false])
    private var reflectionEnabled = false
    private var lastReflectionTime: TimeInterval = -.infinity
    private var memoryPhotoDeadline: TimeInterval?
    private let camera: AVCaptureDevice
    private let rotationCoordinator: AVCaptureDevice.RotationCoordinator
    private var rotationObservation: NSKeyValueObservation?
    private var rotationAngle: CGFloat?
    private let onEvent: @Sendable (Event) -> Void
    private var coverageSensitivity: CameraCoverageSensitivity = .standard
    private var coverageRule = CameraCoverageRule()
    private var handTarget = HandTrackingTarget()
    private var faceTarget = PersonTrackingTarget()
    private let faceRequest = VNDetectFaceRectanglesRequest()
    private var lastFrameTime: TimeInterval = 0
    private var lastDetectedTargetTime: TimeInterval?
    private var isActive = false
    private var lastBudgetUpdate: TimeInterval = -.infinity
    private var appliedCaptureFPS: Int32?
    private var budget = InteractionWorkloadBudget(thermal: .nominal, lowPower: false)
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()

    init(
        camera: AVCaptureDevice,
        rotationCoordinator: AVCaptureDevice.RotationCoordinator,
        onEvent: @escaping @Sendable (Event) -> Void
    ) {
        self.camera = camera
        self.rotationCoordinator = rotationCoordinator
        self.onEvent = onEvent
        super.init()
    }

    func start() {
        rotationObservation = rotationCoordinator.observe(
            \.videoRotationAngleForHorizonLevelCapture,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            // Snap to a cardinal orientation for Vision. Reconfigure only when
            // crossing an orientation boundary, not on every small phone tilt.
            let angle = (coordinator.videoRotationAngleForHorizonLevelCapture / 90).rounded() * 90
            self?.updateRotation(angle.truncatingRemainder(dividingBy: 360))
        }
        queue.async { [self] in
            guard let input = try? AVCaptureDeviceInput(device: camera) else {
                onEvent(.unavailable)
                return
            }

            session.beginConfiguration()
            session.sessionPreset = .vga640x480
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            guard session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                onEvent(.unavailable)
                return
            }
            session.addInput(input)
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: queue)
            if let connection = output.connection(with: .video) {
                // Camera sensors do not all share the screen's orientation.
                // Physically rotate once, using the camera's compensation angle;
                // Vision can then consistently consume upright (.up) buffers.
                let angle = rotationAngle ?? rotationCoordinator.videoRotationAngleForHorizonLevelCapture
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = true
                }
            }
            session.commitConfiguration()
            // Throttling Vision alone still leaves the sensor delivering frames.
            // Keep camera capture bounded too, using a supported frame rate.
            updateBudget(at: ProcessInfo.processInfo.systemUptime)
            lastFrameTime = 0
            lastDetectedTargetTime = nil
            isActive = true
            session.startRunning()
            if session.isRunning { onEvent(.ready) }
            else { onEvent(.unavailable) }
        }
    }

    func setCameraCoverageSensitivity(_ sensitivity: CameraCoverageSensitivity) {
        queue.async { [self] in
            guard coverageSensitivity != sensitivity else { return }
            coverageSensitivity = sensitivity
            coverageRule = CameraCoverageRule(holdDuration: sensitivity.holdDuration, sensitivity: sensitivity)
        }
    }

    func requestMemoryPhoto(before deadline: TimeInterval) {
        queue.async { [self] in
            guard isActive, ProcessInfo.processInfo.systemUptime <= deadline else { return }
            memoryPhotoDeadline = deadline
        }
    }

    func setReflectionEnabled(_ enabled: Bool) {
        queue.async { [self] in
            reflectionEnabled = enabled
            lastReflectionTime = -.infinity
        }
    }

    func stop() {
        queue.async { [self] in
            memoryPhotoDeadline = nil
            reflectionEnabled = false
            isActive = false
            rotationObservation?.invalidate()
            rotationObservation = nil
            session.stopRunning()
            for output in session.outputs {
                (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
            }
        }
    }

    private func updateRotation(_ angle: CGFloat) {
        queue.async { [self] in
            guard rotationAngle != angle else { return }
            rotationAngle = angle
            guard isActive,
                  let connection = session.outputs.first?.connection(with: .video),
                  connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
            // Old bounding boxes belonged to a different image coordinate space.
            coverageRule = CameraCoverageRule(holdDuration: coverageSensitivity.holdDuration, sensitivity: coverageSensitivity)
            handTarget = HandTrackingTarget()
            faceTarget = PersonTrackingTarget()
            onEvent(.orientationChanged)
        }
    }

    private func updateBudget(at time: TimeInterval) {
        guard time - lastBudgetUpdate >= 1 else { return }
        lastBudgetUpdate = time
        let process = ProcessInfo.processInfo
        let level = camera.systemPressureState.level
        budget = InteractionWorkloadBudget(thermal: process.thermalState, lowPower: process.isLowPowerModeEnabled,
                                            cameraUnderPressure: level == .serious || level == .critical || level == .shutdown)
        // Never ask an active format for a frame rate outside its supported range.
        let supported = camera.activeFormat.videoSupportedFrameRateRanges
        guard let rate = [budget.captureFPS, 15, 30].first(where: { candidate in
            supported.contains { $0.minFrameRate <= Double(candidate) && $0.maxFrameRate >= Double(candidate) }
        }), appliedCaptureFPS != rate else { return }
        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            let duration = CMTime(value: 1, timescale: rate)
            if CMTimeCompare(duration, camera.activeVideoMinFrameDuration) < 0 {
                camera.activeVideoMinFrameDuration = duration
                camera.activeVideoMaxFrameDuration = duration
            } else {
                camera.activeVideoMaxFrameDuration = duration
                camera.activeVideoMinFrameDuration = duration
            }
            appliedCaptureFPS = rate
        } catch { /* Keep the last supported configuration if the camera is busy. */ }
    }

    private static func handCandidate(_ observation: VNHumanHandPoseObservation) -> HandTrackingTarget.Candidate? {
        guard let points = try? observation.recognizedPoints(.all) else { return nil }
        let palmJoints: [VNHumanHandPoseObservation.JointName] = [
            .wrist, .indexMCP, .middleMCP, .ringMCP, .littleMCP
        ]
        let palm = palmJoints.compactMap { points[$0] }.filter { $0.confidence >= 0.25 }
        let visible = points.values.filter { $0.confidence >= 0.25 }
        guard palm.count >= 2, visible.count >= 5 else { return nil }
        let center = CGPoint(
            x: palm.reduce(CGFloat.zero) { $0 + $1.location.x } / CGFloat(palm.count),
            y: palm.reduce(CGFloat.zero) { $0 + $1.location.y } / CGFloat(palm.count)
        )
        let xs = visible.map { $0.location.x }
        let ys = visible.map { $0.location.y }
        let area = ((xs.max() ?? 0) - (xs.min() ?? 0)) * ((ys.max() ?? 0) - (ys.min() ?? 0))
        // A wrist wave barely moves the palm center but moves the fingertips.
        // Prefer one stable fingertip for gesture callbacks; gaze uses faces only.
        let wavePoint = [VNHumanHandPoseObservation.JointName.middleTip, .indexTip, .ringTip]
            .compactMap { points[$0] }
            .first { $0.confidence >= 0.25 }?.location
        let fingerJoints: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] = [
            (.indexMCP, .indexPIP, .indexTip), (.middleMCP, .middlePIP, .middleTip),
            (.ringMCP, .ringPIP, .ringTip), (.littleMCP, .littlePIP, .littleTip)
        ]
        func recognizedFingers(minimumConfidence: Float) -> [FistGestureRule.Finger] {
            fingerJoints.compactMap { base, middle, tip in
                guard let base = points[base], let middle = points[middle], let tip = points[tip],
                      min(base.confidence, middle.confidence, tip.confidence) >= minimumConfidence else { return nil }
                return .init(base: base.location, middle: middle.location, tip: tip.location)
            }
        }
        let fingers = recognizedFingers(minimumConfidence: 0.2)
        let offerFingers = recognizedFingers(minimumConfidence: 0.15)
        let wrist = points[.wrist]
        let isFist = wrist.map { $0.confidence >= 0.2 && FistGestureRule.isClosedFist(wrist: $0.location, fingers: fingers) } ?? false
        // Wrist-to-middle-knuckle scale is less affected by fingers curling than
        // the whole hand's bounding box. Growth approximates camera approach.
        let palmArea: CGFloat
        if let wrist, let middleBase = points[.middleMCP], min(wrist.confidence, middleBase.confidence) >= 0.2 {
            palmArea = pow(hypot(wrist.location.x - middleBase.location.x, wrist.location.y - middleBase.location.y), 2)
        } else {
            palmArea = 0
        }
        return HandTrackingTarget.Candidate(center: center, area: area, wavePoint: wavePoint,
                                              isFist: isFist, isOfferhand: wrist.map {
                                                  $0.confidence >= 0.2 && OfferhandGestureRule.isDownwardOpenHand(wrist: $0.location, fingers: offerFingers)
                                              } ?? false, palmArea: palmArea, isRaisedHand: wrist.map { wrist in
                                                  wrist.confidence >= 0.2 && !isFist && fingers.filter {
                                                      $0.tip.y > $0.base.y && $0.tip.y > wrist.location.y + 0.04
                                                  }.count >= 3
                                              } ?? false)
    }

    /// Estimate lens obstruction from dark regions or blurred, red light through a finger.
    /// This is an image heuristic; a camera frame cannot measure physical lens coverage.
    private static func coveredFraction(in buffer: CVPixelBuffer, sensitivity: CameraCoverageSensitivity) -> Double {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return 0 }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return 0 }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let pixels = UnsafeBufferPointer(start: bytes, count: stride * height)
        return CameraCoverageEstimator.coveredFraction(bgra: pixels, width: width, height: height,
                                                       bytesPerRow: stride, sensitivity: sensitivity)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        updateBudget(at: now)
        // Keep face/gesture tracking responsive, then back off when neither is visible.
        let isTrackingTarget = lastDetectedTargetTime.map { now - $0 < 0.75 } ?? false
        let interval = 1 / (isTrackingTarget ? budget.trackingFPS : budget.searchingFPS)
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // The tutorial's brief cover must be sampled before throttling Vision work.
        let detectsBriefCover = coverageSensitivity == .onboarding
        if detectsBriefCover,
           coverageRule.receive(coveredFraction: Self.coveredFraction(in: pixelBuffer, sensitivity: coverageSensitivity), at: now) {
            onEvent(.cameraCovered)
        }
        guard now - lastFrameTime >= interval - 0.001 else { return }
        lastFrameTime = now

        if reflectionEnabled, now - lastReflectionTime >= 0.125 {
            lastReflectionTime = now
            let source = CIImage(cvPixelBuffer: pixelBuffer)
            let scale = min(256 / source.extent.width, 256 / source.extent.height)
            let scaled = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            if let frame = photoContext.createCGImage(scaled, from: scaled.extent) {
                onEvent(.reflection(frame))
            }
        }

        if let deadline = memoryPhotoDeadline {
            memoryPhotoDeadline = nil
            // The existing output already rotates upright and mirrors the front camera.
            // Distort only the saved photo; Vision below still receives the original buffer.
            // Encode one frame; never retain the live camera buffer on the main actor.
            if now <= deadline {
                let image = MemoryPhotoFisheye.apply(to: CIImage(cvPixelBuffer: pixelBuffer))
                if let jpeg = photoContext.jpegRepresentation(of: image,
                    colorSpace: CGColorSpaceCreateDeviceRGB(),
                    options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9]) {
                    onEvent(.memoryPhoto(jpeg))
                }
            }
        }

        if !detectsBriefCover,
           coverageRule.receive(coveredFraction: Self.coveredFraction(in: pixelBuffer, sensitivity: coverageSensitivity), at: now) {
            onEvent(.cameraCovered)
        }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        let faces: [PersonTrackingTarget.Candidate]
        do {
            try handler.perform([faceRequest])
            faces = (faceRequest.results ?? []).map {
                .init(bounds: $0.boundingBox, confidence: $0.confidence)
            }
        } catch { faces = [] }
        let faceCenter = faceTarget.selectFace(from: faces, at: now)

        // Preserve the existing fist interaction, but never use a hand for gaze.
        let hands: [HandTrackingTarget.Candidate]
        do {
            try handler.perform([handRequest])
            hands = (handRequest.results ?? []).compactMap(Self.handCandidate)
        } catch { hands = [] }
        if faceCenter != nil || !hands.isEmpty { lastDetectedTargetTime = now }
        let handCenter = handTarget.selectHand(from: hands, at: now)
        let selectedHand = hands.first { $0.center == handCenter }
        onEvent(.sample(face: faceCenter, hand: selectedHand, hands: hands))
    }
}
