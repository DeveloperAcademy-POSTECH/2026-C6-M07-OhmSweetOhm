// DeviceMotionController.swift
// CoreMotion 센서 값을 읽어 ShakeDetector에 전달합니다.
// 중력을 뺀 가속도와 회전 속도를 사용하며, 오래된 샘플은 반응시키지 않습니다.
// generation은 실행 회차 번호입니다. 중단한 뒤 도착한 이전 콜백은 이 번호로 무시합니다.

import Combine
import CoreMotion
import Foundation

@MainActor
final class DeviceMotionController: ObservableObject {
    @Published private(set) var status = "넘어짐 감지 대기"
    private let manager = CMMotionManager()
    private var detector = ShakeDetector()
    private var generation: UInt64 = 0

    func start(onFall: @escaping @MainActor (TimeInterval) -> Void) {
        stop()
        guard manager.isDeviceMotionAvailable else {
            status = "이 기기에서는 넘어짐 센서를 사용할 수 없어요"
            return
        }
        status = "옆으로 빠르게 넘어지면 Dizzy"
        let token = generation
        manager.deviceMotionUpdateInterval = 1.0 / 50.0
        // Sensor fusion removes gravity using both accelerometer and gyro.
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            let sample: PhysicalMotionSample?
            if let motion {
                let acceleration = motion.userAcceleration
                let gravity = motion.gravity
                let rotation = motion.rotationRate
                let unit = PhysicalMotionSample.standardGravity
                sample = PhysicalMotionSample(
                    time: motion.timestamp,
                    acceleration: .init(x: acceleration.x * unit, y: acceleration.y * unit, z: acceleration.z * unit),
                    gravity: .init(x: gravity.x * unit, y: gravity.y * unit, z: gravity.z * unit),
                    angularSpeed: sqrt(rotation.x * rotation.x + rotation.y * rotation.y + rotation.z * rotation.z)
                )
            } else {
                sample = nil
            }
            let failed = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                if failed {
                    self.stop()
                    self.status = "넘어짐 센서를 시작하지 못했어요"
                } else if let sample,
                          ProcessInfo.processInfo.systemUptime - sample.time < 0.15,
                          self.detector.receive(sample) {
                    onFall(ProcessInfo.processInfo.systemUptime)
                }
            }
        }
    }

    func stop() {
        generation &+= 1
        manager.stopDeviceMotionUpdates()
        detector = ShakeDetector()
        status = "넘어짐 감지 대기"
    }
}
