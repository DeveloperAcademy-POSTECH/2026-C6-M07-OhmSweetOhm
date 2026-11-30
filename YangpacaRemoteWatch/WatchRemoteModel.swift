import Combine
import Foundation
import WatchKit
@preconcurrency import WatchConnectivity

@MainActor
final class WatchRemoteModel: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var connectionStatus = "iPhone 연결 확인 중"
    @Published private(set) var isSending = false
    @Published private(set) var message: String?
    @Published private(set) var hasError = false
    @Published private(set) var interactionModeEnabled = false
    @Published private(set) var activeButton: ShowcaseButton?
    private var activeCommandID: UUID?
    private var completedCommandID: UUID?
    private var modeSyncID: UUID?

    private func clearActivity() {
        activeButton = nil
        activeCommandID = nil
    }
    private var pendingID: UUID?
    private var pendingDeadline: Date?
    private var photoResultID: UUID?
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
        recoverExpiredRequest()
        if button == .cancel {
            timeout?.cancel()
            pendingID = nil
            pendingDeadline = nil
            photoResultID = nil
            modeSyncID = nil
            isSending = false
        }
        guard !isSending else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            message = "페어링된 iPhone에서 양파카 앱을 열어 주세요"
            hasError = true
            WKInterfaceDevice.current().play(.failure)
            return
        }
        modeSyncID = nil
        let command = ShowcaseCommand(button: button)
        guard let data = try? JSONEncoder().encode(command) else { return }
        timeout?.cancel()
        pendingID = command.id
        pendingDeadline = .now.addingTimeInterval(5)
        photoResultID = button == .takePhoto ? command.id : nil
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
                guard let self, self.pendingID == command.id else { return }
                if reply.accepted {
                    if button == .cancel { self.clearActivity() }
                    else if reply.isExecuting == true, self.completedCommandID != command.id {
                        self.activeButton = button
                        self.activeCommandID = command.id
                    }
                }
                self.finish(command.id, error: !reply.accepted, message: reply.message)
            }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in
                self?.finish(command.id, error: true, message: "연결이 끊겼어요. 양파카를 확인하고 다시 눌러 주세요")
            }
        })
    }

    func setInteractionMode(_ enabled: Bool) {
        recoverExpiredRequest()
        guard !isSending else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            message = "페어링된 iPhone에서 양파카 앱을 열어 주세요"
            hasError = true
            WKInterfaceDevice.current().play(.failure)
            return
        }
        modeSyncID = nil
        let command = InteractionModeCommand(enabled: enabled)
        guard let data = try? JSONEncoder().encode(command) else { return }
        let previousMode = interactionModeEnabled
        interactionModeEnabled = enabled
        pendingID = command.id
        pendingDeadline = .now.addingTimeInterval(5)
        photoResultID = nil
        isSending = true
        hasError = false
        message = enabled ? "인터렉션 모드 켜는 중…" : "인터렉션 모드 끄는 중…"
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard let self, self.pendingID == command.id else { return }
            self.interactionModeEnabled = previousMode
            self.finish(command.id, error: true, message: "모드 변경을 확인하지 못했어요")
            self.refreshInteractionMode()
        }
        session.sendMessageData(data, replyHandler: { [weak self] data in
            let reply = try? JSONDecoder().decode(ShowcaseReply.self, from: data)
            Task { @MainActor in
                guard let self, self.pendingID == command.id else { return }
                guard let reply, reply.id == command.id else {
                    self.interactionModeEnabled = previousMode
                    self.finish(command.id, error: true, message: "모드 변경을 확인하지 못했어요")
                    self.refreshInteractionMode()
                    return
                }
                if let enabled = reply.interactionModeEnabled {
                    self.interactionModeEnabled = enabled
                } else {
                    self.interactionModeEnabled = previousMode
                }
                self.finish(command.id, error: !reply.accepted, message: reply.message)
            }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in
                guard let self, self.pendingID == command.id else { return }
                self.interactionModeEnabled = previousMode
                self.finish(command.id, error: true, message: "연결이 끊겼어요. 다시 눌러 주세요")
                self.refreshInteractionMode()
            }
        })
    }

    func refreshConnectionStatus() {
        let session = WCSession.default
        if !session.isReachable { clearActivity() }
        if session.activationState != .activated {
            connectionStatus = "iPhone 연결 준비 중"
        } else if !session.isCompanionAppInstalled {
            connectionStatus = "iPhone 앱 설치 필요"
        } else {
            connectionStatus = session.isReachable ? "iPhone 연결됨" : "iPhone 응답 대기 · 앱을 열어 주세요"
        }
    }

    func refreshInteractionMode() {
        refreshConnectionStatus()
        recoverExpiredRequest()
        let session = WCSession.default
        guard !isSending, session.activationState == .activated, session.isReachable else { return }
        let command = InteractionModeCommand()
        guard let data = try? JSONEncoder().encode(command) else { return }
        modeSyncID = command.id
        session.sendMessageData(data, replyHandler: { [weak self] data in
            let reply = try? JSONDecoder().decode(ShowcaseReply.self, from: data)
            Task { @MainActor in
                guard let self, !self.isSending, self.modeSyncID == command.id,
                      let reply, reply.accepted, reply.id == command.id,
                      let enabled = reply.interactionModeEnabled else { return }
                self.interactionModeEnabled = enabled
                if let executing = reply.isExecuting {
                    let stillRunning = executing && reply.activeCommandID != self.completedCommandID
                    self.activeButton = stillRunning ? reply.activeButton : nil
                    self.activeCommandID = stillRunning ? reply.activeCommandID : nil
                }
                self.modeSyncID = nil
            }
        }, errorHandler: { _ in })
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.refreshInteractionMode() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        Task { @MainActor [weak self] in
            // Context delivery may lag behind a newer toggle acknowledgement.
            // Query the phone instead of restoring that stale cached value.
            self?.refreshInteractionMode()
        }
    }

    private func finish(_ id: UUID, error: Bool, message: String) {
        guard pendingID == id else { return }
        timeout?.cancel()
        timeout = nil
        pendingID = nil
        pendingDeadline = nil
        isSending = false
        hasError = error
        self.message = message
        WKInterfaceDevice.current().play(error ? .failure : .click)
    }

    // A sleeping watch may suspend the timeout task. Recheck wall time when
    // it becomes active, before the disabled buttons can trap the user.
    private func recoverExpiredRequest() {
        guard let id = pendingID, let deadline = pendingDeadline, Date.now >= deadline else { return }
        finish(id, error: true, message: "응답 대기가 끝났어요. 다시 눌러 주세요")
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
        let reply = try? JSONDecoder().decode(ShowcaseReply.self, from: data)
        Task { @MainActor [weak self] in
            guard let self, let reply, let id = reply.id else { return }
            if reply.isExecuting == false, self.activeCommandID == id || self.pendingID == id {
                self.completedCommandID = id
                if self.activeCommandID == id { self.clearActivity() }
            }
            guard self.photoResultID == id else { return }
            self.photoResultID = nil
            if self.pendingID == id {
                self.finish(id, error: !reply.accepted, message: reply.message)
            } else if !self.isSending {
                self.hasError = !reply.accepted
                self.message = reply.message
                WKInterfaceDevice.current().play(reply.accepted ? .click : .failure)
            }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            if failed {
                self?.message = "iPhone 연결을 확인해 주세요"
                self?.hasError = true
            } else {
                self?.refreshInteractionMode()
            }
        }
    }
}
