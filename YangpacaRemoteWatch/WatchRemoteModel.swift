import Combine
import Foundation
import WatchKit
@preconcurrency import WatchConnectivity

@MainActor
final class WatchRemoteModel: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var isSending = false
    @Published private(set) var message: String?
    @Published private(set) var hasError = false
    private var pendingID: UUID?
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        guard WCSession.isSupported() else {
            message = "이 워치에서 연결을 사용할 수 없어요"
            hasError = true
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ button: ShowcaseButton) {
        guard !isSending else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            message = "페어링된 iPhone에서 OhmSweetOhm 앱을 열어 주세요"
            hasError = true
            WKInterfaceDevice.current().play(.failure)
            return
        }
        let command = ShowcaseCommand(button: button)
        guard let data = try? JSONEncoder().encode(command) else { return }
        pendingID = command.id
        isSending = true
        hasError = false
        message = "\(button.title) · 전달 중"
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.finish(command.id, error: true, message: "응답을 확인하지 못했어요. 양파카를 확인해 주세요")
        }
        // Immediate messages only: never replay motor commands after reconnect.
        session.sendMessageData(data, replyHandler: { [weak self] data in
            let reply = try? JSONDecoder().decode(ShowcaseReply.self, from: data)
            Task { @MainActor in
                guard let reply, reply.id == command.id else {
                    self?.finish(command.id, error: true, message: "응답을 확인하지 못했어요")
                    return
                }
                self?.finish(command.id, error: !reply.accepted, message: reply.message)
            }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in
                self?.finish(command.id, error: true, message: "연결이 끊겼어요. 양파카를 확인하고 다시 눌러 주세요")
            }
        })
    }

    private func finish(_ id: UUID, error: Bool, message: String) {
        guard pendingID == id else { return }
        timeout?.cancel()
        timeout = nil
        pendingID = nil
        isSending = false
        hasError = error
        self.message = message
        WKInterfaceDevice.current().play(error ? .failure : .click)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            if failed {
                self?.message = "iPhone 연결을 확인해 주세요"
                self?.hasError = true
            }
        }
    }
}
