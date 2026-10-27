import AVFoundation
import Combine
import SwiftUI
import Vision
import UIKit

@MainActor
final class OSOHandTrackingController: ObservableObject {
    @Published private(set) var gazeOffset: CGSize = .zero
    @Published private(set) var gazePhase: OSOGazeMotion.Phase = .searching
    @Published private(set) var cameraMessage: String?
    @Published private(set) var trackingStatus = "손 찾는 중"

    private var capture: OSOHandCapture?
    private var generation = 0
    private var lastHandTime: TimeInterval?
    @Published private(set) var canCalibrate = false
    private var motion = OSOGazeMotion()
    var allowsAutonomousMotion = true
    private var latestHandCenter: CGPoint?
    private var neutralCenter = CGPoint(x: 0.5, y: 0.5)
    private var displayLink: CADisplayLink?
    private var onHandSample: (@MainActor (CGPoint?, TimeInterval) -> Void)?
    private var onFistSample: (@MainActor (OSOHandTrackingTarget.Candidate?, TimeInterval) -> Void)?
    private var onTrackingReset: (@MainActor () -> Void)?

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "eyeGazeNeutralX") != nil,
           defaults.object(forKey: "eyeGazeNeutralY") != nil {
            let x = defaults.double(forKey: "eyeGazeNeutralX")
            let y = defaults.double(forKey: "eyeGazeNeutralY")
            if (0...1).contains(x), (0...1).contains(y) {
                neutralCenter = CGPoint(x: x, y: y)
            }
        }
    }

    func calibrateNeutralCenter() {
        guard canCalibrate, let latestHandCenter else { return }
        neutralCenter = latestHandCenter
        UserDefaults.standard.set(neutralCenter.x, forKey: "eyeGazeNeutralX")
        UserDefaults.standard.set(neutralCenter.y, forKey: "eyeGazeNeutralY")
        motion.reset()
        motion.receive(.zero, at: ProcessInfo.processInfo.systemUptime)
    }

    func start(
        onHandSample: @escaping @MainActor (CGPoint?, TimeInterval) -> Void = { _, _ in },
        onFistSample: @escaping @MainActor (OSOHandTrackingTarget.Candidate?, TimeInterval) -> Void = { _, _ in },
        onTrackingReset: @escaping @MainActor () -> Void = {}
    ) async {
        stop()
        self.onHandSample = onHandSample
        self.onFistSample = onFistSample
        self.onTrackingReset = onTrackingReset
        let token = generation
        cameraMessage = nil
        trackingStatus = "손 찾는 중"

        // Presence does not depend on camera permission or camera availability.
        let target = OSOGazeDisplayLinkTarget(controller: self)
        let link = CADisplayLink(target: target, selector: #selector(OSOGazeDisplayLinkTarget.tick(_:)))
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
            cameraMessage = "손 따라보기를 사용하려면 설정에서 카메라 접근을 허용해주세요"
            return
        }

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            cameraMessage = "전면 카메라를 사용할 수 없어요"
            return
        }
        let rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        let capture = OSOHandCapture(camera: camera, rotationCoordinator: rotationCoordinator) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                switch event {
                case let .hand(hand):
                    let now = ProcessInfo.processInfo.systemUptime
                    let center = hand?.center
                    // Closed-fist motion belongs to Angry, not greeting waves.
                    self.onHandSample?(hand?.isFist == true ? nil : (hand?.wavePoint ?? center), now)
                    self.onFistSample?(hand, now)
                    guard let center else { return }
                    self.lastHandTime = ProcessInfo.processInfo.systemUptime
                    let target = OSOHandTrackingTarget.gazeOffset(for: center, neutralCenter: self.neutralCenter)
                    self.latestHandCenter = center
                    if !self.canCalibrate { self.canCalibrate = true }
                    self.motion.receive(target, at: ProcessInfo.processInfo.systemUptime)
                    if self.cameraMessage != nil { self.cameraMessage = nil }
                case .orientationChanged:
                    self.onTrackingReset?()
                    self.lastHandTime = nil
                    self.trackingStatus = "손 찾는 중"
                    self.latestHandCenter = nil
                    self.canCalibrate = false
                    self.motion.reset()
                    self.gazePhase = .searching
                    self.gazeOffset = .zero
                case .unavailable:
                    self.onTrackingReset?()
                    self.cameraMessage = "지금은 카메라를 사용할 수 없어 손 따라보기가 쉬고 있어요"
                    self.lastHandTime = nil
                    self.trackingStatus = "손 찾는 중"
                    self.latestHandCenter = nil
                    self.canCalibrate = false
                    self.motion.reset()
                    self.gazePhase = .searching
                    self.gazeOffset = .zero
                }
            }
        }
        self.capture = capture
        capture.start()

    }

    fileprivate func renderGaze() {
        let now = ProcessInfo.processInfo.systemUptime
        let offset = motion.advance(to: now, allowsAutonomousMotion: allowsAutonomousMotion)
        if gazeOffset != offset {
            let transaction = Transaction(animation: nil)
            withTransaction(transaction) { gazeOffset = offset }
        }
        if gazePhase != motion.phase { gazePhase = motion.phase }
        let canCalibrate = lastHandTime.map { now - $0 < 0.25 } ?? false
        if self.canCalibrate != canCalibrate { self.canCalibrate = canCalibrate }
        let status: String
        switch motion.phase {
        case .acquiring: status = "손 발견 · 시선 맞추는 중"
        case .pursuing: status = "손을 따라보는 중"
        case .fixating: status = "손을 바라보는 중"
        case .holding: status = "마지막 손 위치를 바라보는 중"
        case .returning: status = "중앙으로 돌아오는 중"
        case .searching: status = "손 찾는 중"
        }
        if trackingStatus != status { trackingStatus = status }
    }

    func stop() {
        onHandSample = nil
        onFistSample = nil
        onTrackingReset = nil
        generation += 1
        displayLink?.invalidate()
        displayLink = nil
        capture?.stop()
        capture = nil
        lastHandTime = nil
        latestHandCenter = nil
        canCalibrate = false
        motion.reset()
        gazePhase = .searching
        gazeOffset = .zero
    }
}

@MainActor
private final class OSOGazeDisplayLinkTarget: NSObject {
    private weak var controller: OSOHandTrackingController?

    init(controller: OSOHandTrackingController) {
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
nonisolated private final class OSOHandCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Event: Sendable {
        case hand(OSOHandTrackingTarget.Candidate?)
        case orientationChanged
        case unavailable
    }

    private let queue = DispatchQueue(label: "com.ohmsweetohm.hand-tracking", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let camera: AVCaptureDevice
    private let rotationCoordinator: AVCaptureDevice.RotationCoordinator
    private var rotationObservation: NSKeyValueObservation?
    private var rotationAngle: CGFloat?
    private let onEvent: @Sendable (Event) -> Void
    private var target = OSOHandTrackingTarget()
    private var lastFrameTime: TimeInterval = 0
    private var lastDetectedHandTime: TimeInterval?
    private var isActive = false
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
            do {
                try camera.lockForConfiguration()
                defer { camera.unlockForConfiguration() }
                if camera.activeFormat.videoSupportedFrameRateRanges.contains(where: {
                    $0.minFrameRate <= 30 && $0.maxFrameRate >= 30
                }) {
                    let duration = CMTime(value: 1, timescale: 30)
                    camera.activeVideoMinFrameDuration = duration
                    camera.activeVideoMaxFrameDuration = duration
                }
            } catch {
                // Capture can still run with its default rate if locking fails.
            }
            lastFrameTime = 0
            lastDetectedHandTime = nil
            isActive = true
            session.startRunning()
            if !session.isRunning { onEvent(.unavailable) }
        }
    }

    func stop() {
        queue.async { [self] in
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
            target = OSOHandTrackingTarget()
            onEvent(.orientationChanged)
        }
    }

    private static func handCandidate(_ observation: VNHumanHandPoseObservation) -> OSOHandTrackingTarget.Candidate? {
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
        // Prefer one stable fingertip; keep gaze tracking anchored to the palm.
        let wavePoint = [VNHumanHandPoseObservation.JointName.middleTip, .indexTip, .ringTip]
            .compactMap { points[$0] }
            .first { $0.confidence >= 0.25 }?.location
        let fingerJoints: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] = [
            (.indexMCP, .indexPIP, .indexTip), (.middleMCP, .middlePIP, .middleTip),
            (.ringMCP, .ringPIP, .ringTip), (.littleMCP, .littlePIP, .littleTip)
        ]
        let fingers: [OSOFistGestureRule.Finger] = fingerJoints.compactMap { base, middle, tip in
            guard let base = points[base], let middle = points[middle], let tip = points[tip],
                  min(base.confidence, middle.confidence, tip.confidence) >= 0.2 else { return nil }
            return .init(base: base.location, middle: middle.location, tip: tip.location)
        }
        let wrist = points[.wrist]
        let isFist = wrist.map { $0.confidence >= 0.2 && OSOFistGestureRule.isClosedFist(wrist: $0.location, fingers: fingers) } ?? false
        // Wrist-to-middle-knuckle scale is less affected by fingers curling than
        // the whole hand's bounding box. Growth approximates camera approach.
        let palmArea: CGFloat
        if let wrist, let middleBase = points[.middleMCP], min(wrist.confidence, middleBase.confidence) >= 0.2 {
            palmArea = pow(hypot(wrist.location.x - middleBase.location.x, wrist.location.y - middleBase.location.y), 2)
        } else {
            palmArea = 0
        }
        return OSOHandTrackingTarget.Candidate(center: center, area: area, wavePoint: wavePoint,
                                              isFist: isFist, palmArea: palmArea)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Keep tracking responsive, then back off once the hand has been gone
        // long enough for gaze hold/return and gesture-release handling.
        let isTrackingHand = lastDetectedHandTime.map { now - $0 < 0.75 } ?? false
        let interval = isTrackingHand ? 1.0 / 15.0 : 1.0 / 5.0
        guard now - lastFrameTime >= interval - 0.001,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrameTime = now

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([handRequest])
            let hands = (handRequest.results ?? []).compactMap(Self.handCandidate)
            if !hands.isEmpty { lastDetectedHandTime = now }
            let center = target.selectHand(from: hands, at: now)
            let selected = hands.first { $0.center == center }
            onEvent(.hand(selected))
        } catch {
            onEvent(.hand(nil))
        }
    }
}
