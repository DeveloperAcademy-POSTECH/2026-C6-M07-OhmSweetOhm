import Combine
import Foundation
import UIKit
@preconcurrency import WatchConnectivity

/// Routes remote buttons through the product app's existing expression pipeline.
@MainActor
final class WatchRemoteReceiver: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var status = "워치 리모콘 연결 대기"
    var isEyeScreenActive = false
    private let presentation: EmotionPresentationController
    private let device: DeviceConnectionManager
    private var gate = ShowcaseCommandGate()

    init(presentation: EmotionPresentationController, device: DeviceConnectionManager) {
        self.presentation = presentation
        self.device = device
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private func receive(_ data: Data) -> ShowcaseReply {
        guard data.count < 2048,
              let command = try? JSONDecoder().decode(ShowcaseCommand.self, from: data) else {
            return ShowcaseReply(id: nil, accepted: false, message: "지원하지 않는 리모콘 요청입니다")
        }
        func reject(_ message: String) -> ShowcaseReply {
            status = message
            return ShowcaseReply(id: command.id, accepted: false, message: message)
        }
        guard isEyeScreenActive, UIApplication.shared.applicationState == .active else {
            return reject("OhmSweetOhm 앱에서 눈 화면을 열어 주세요")
        }
        guard device.state.isReady, !device.isLegacyNFCConnection else {
            return reject("OhmSweetOhm 앱에서 ESP32를 연결해 주세요")
        }
        guard gate.accept(command) else {
            return reject("만료되었거나 중복된 요청입니다. 다시 눌러 주세요")
        }
        // The presenter commits eyes and invokes the app's existing BLE callback.
        // Never send a second body command directly from this receiver.
        presentation.presentRemoteExpression(command.button.expression)
        status = "워치 · \(command.button.title) 요청 수신"
        return ShowcaseReply(id: command.id, accepted: true, message: "\(command.button.title) · 요청 수신")
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data,
                             replyHandler: @escaping (Data) -> Void) {
        Task { @MainActor [weak self] in
            let reply = self?.receive(data)
                ?? ShowcaseReply(id: nil, accepted: false, message: "양파카 앱을 다시 열어 주세요")
            if let result = try? JSONEncoder().encode(reply) { replyHandler(result) }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            self?.status = failed ? "워치 연결을 확인해 주세요" : "워치 리모콘 준비됨"
        }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
