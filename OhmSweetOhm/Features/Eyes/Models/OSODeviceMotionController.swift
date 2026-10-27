import Combine
import CoreMotion
import Foundation

@MainActor
final class OSODeviceMotionController: ObservableObject {
    @Published private(set) var status = "흔들기 감지 대기"
    private let manager = CMMotionManager()
    private var detector = OSOShakeDetector()
    private var generation: UInt64 = 0

    func start(onShake: @escaping @MainActor (TimeInterval) -> Void) {
        stop()
        guard manager.isDeviceMotionAvailable else {
            status = "이 기기에서는 흔들기 센서를 사용할 수 없어요"
            return
        }
        status = "강하게 흔들면 Dizzy"
        let token = generation
        manager.deviceMotionUpdateInterval = 1.0 / 50.0
        // Sensor fusion removes gravity using both accelerometer and gyro.
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            let sample = motion.map {
                let a = $0.userAcceleration
                let g = $0.gravity
                let r = $0.rotationRate
                let unit = OSOPhysicalMotionSample.standardGravity
                return OSOPhysicalMotionSample(
                    time: $0.timestamp,
                    acceleration: .init(x: a.x * unit, y: a.y * unit, z: a.z * unit),
                    gravity: .init(x: g.x * unit, y: g.y * unit, z: g.z * unit),
                    angularSpeed: sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
                )
            }
            let failed = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                if failed {
                    self.stop()
                    self.status = "흔들기 센서를 시작하지 못했어요"
                } else if let sample,
                          ProcessInfo.processInfo.systemUptime - sample.time < 0.15,
                          self.detector.receive(sample) {
                    onShake(ProcessInfo.processInfo.systemUptime)
                }
            }
        }
    }

    func stop() {
        generation &+= 1
        manager.stopDeviceMotionUpdates()
        detector = OSOShakeDetector()
        status = "흔들기 감지 대기"
    }
}
