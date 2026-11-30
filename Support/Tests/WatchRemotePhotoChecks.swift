// Compile with WatchRemoteModel.swift after removing only the WatchKit and
// WatchConnectivity imports; these transport doubles exercise the real model.
import Foundation

enum WCSessionActivationState { case activated }
protocol WCSessionDelegate: AnyObject {}
final class WCSession: @unchecked Sendable {
    static let `default` = WCSession()
    static func isSupported() -> Bool { true }
    weak var delegate: WCSessionDelegate?
    var activationState = WCSessionActivationState.activated
    var isReachable = true
    var isCompanionAppInstalled = true
    var replies: [(Data) -> Void] = []
    var errors: [(Error) -> Void] = []
    func activate() {}
    func sendMessageData(_ data: Data, replyHandler: @escaping (Data) -> Void,
                         errorHandler: @escaping (Error) -> Void) {
        replies.append(replyHandler)
        errors.append(errorHandler)
        sent.append(data)
    }
    var sent: [Data] = []
}
enum WKHapticType { case failure, click }
struct WKInterfaceDevice {
    static func current() -> Self { Self() }
    func play(_ type: WKHapticType) {}
}

@main
struct WatchRemotePhotoChecks {
    @MainActor static func main() async throws {
        let model = WatchRemoteModel()
        let session = WCSession.default
        func command() throws -> ShowcaseCommand {
            try JSONDecoder().decode(ShowcaseCommand.self, from: session.sent.last!)
        }
        func encoded(_ id: UUID, _ message: String, accepted: Bool = true) throws -> Data {
            try JSONEncoder().encode(ShowcaseReply(id: id, accepted: accepted, message: message))
        }
        func settle() async { try? await Task.sleep(for: .milliseconds(30)) }

        model.send(.dance)
        let activeDance = try command()
        let danceAck = session.replies.last!
        danceAck(try JSONEncoder().encode(ShowcaseReply(id: activeDance.id, accepted: true,
            message: "춤 시작", isExecuting: true)))
        await settle()
        assert(model.activeButton == .dance && !model.isSending,
            "An accepted action stays highlighted after transport acknowledgement")
        model.send(.happy)
        let rejectedHappy = try command()
        session.replies.last!(try encoded(rejectedHappy.id, "거절", accepted: false))
        await settle()
        assert(model.activeButton == .dance, "A rejected replacement must preserve the running action")
        model.session(session, didReceiveMessageData: try JSONEncoder().encode(
            ShowcaseReply(id: activeDance.id, accepted: true, message: "완료", isExecuting: false)))
        await settle()
        assert(model.activeButton == nil)
        danceAck(try JSONEncoder().encode(ShowcaseReply(id: activeDance.id, accepted: true,
            message: "늦은 응답", isExecuting: true)))
        await settle()
        assert(model.activeButton == nil, "Late acknowledgements cannot reactivate completed actions")
        model.send(.nod)
        let fastAction = try command()
        model.session(session, didReceiveMessageData: try JSONEncoder().encode(
            ShowcaseReply(id: fastAction.id, accepted: true, message: "완료", isExecuting: false)))
        await settle()
        session.replies.last!(try JSONEncoder().encode(ShowcaseReply(id: fastAction.id, accepted: true,
            message: "시작 응답", isExecuting: true)))
        await settle()
        assert(model.activeButton == nil, "Completion arriving before acknowledgement must win")
        model.send(.carrot)
        let carrot = try command()
        session.replies.last!(try JSONEncoder().encode(ShowcaseReply(id: carrot.id, accepted: true,
            message: "당근 표시", isExecuting: true)))
        await settle()
        assert(model.activeButton == .carrot)
        model.send(.cancel)
        let stop = try command()
        session.replies.last!(try encoded(stop.id, "취소"))
        await settle()
        assert(model.activeButton == nil)

        model.refreshConnectionStatus()
        assert(model.connectionStatus == "iPhone 연결됨")
        session.isReachable = false
        model.refreshConnectionStatus()
        assert(model.connectionStatus.contains("응답 대기"))
        session.isReachable = true
        model.send(.pairingTest)
        let ping = try command()
        assert(ping.button == .pairingTest)
        session.replies.last!(try encoded(ping.id, "테스트 성공"))
        await settle()
        assert(!model.hasError && model.message == "테스트 성공")
        model.send(.takePhoto)
        let interrupted = try command()
        let staleReply = session.replies.last!
        model.send(.cancel)
        let cancel = try command()
        assert(cancel.button == .cancel && cancel.id != interrupted.id)
        staleReply(try encoded(interrupted.id, "늦은 촬영 응답"))
        await settle()
        assert(model.isSending && model.message == "즉시 취소 · 전달 중")
        session.replies.last!(try encoded(cancel.id, "취소 완료"))
        await settle()
        model.session(session, didReceiveMessageData: try encoded(interrupted.id, "촬영 완료"))
        await settle()
        assert(!model.isSending && model.message == "취소 완료")

        model.send(.takePhoto)
        let photo = try command()
        assert(model.isSending)
        session.replies.last!(try encoded(photo.id, "촬영 시작"))
        await settle()
        assert(!model.isSending, "Photo acknowledgement must unlock every button")
        model.session(session, didReceiveMessageData: try encoded(photo.id, "촬영 완료"))
        await settle()
        assert(model.message == "촬영 완료" && !model.isSending)

        model.send(.takePhoto)
        let nextPhoto = try command()
        let delayedAck = session.replies.last!
        delayedAck(try encoded(nextPhoto.id, "촬영 시작"))
        await settle()
        model.send(.dance)
        let dance = try command()
        model.session(session, didReceiveMessageData: try encoded(nextPhoto.id, "이전 촬영 완료"))
        delayedAck(try encoded(nextPhoto.id, "늦은 응답"))
        await settle()
        assert(model.isSending && model.message == "춤추기 · 전달 중",
               "Old photo replies must not finish or overwrite a newer command")
        session.replies.last!(try encoded(dance.id, "춤추기 수신"))
        await settle()
        assert(!model.isSending)

        model.send(.takePhoto)
        let failedPhoto = try command()
        session.replies.last!(try encoded(failedPhoto.id, "촬영 시작"))
        await settle()
        model.session(session, didReceiveMessageData: try encoded(failedPhoto.id, "촬영 취소", accepted: false))
        await settle()
        assert(!model.isSending && model.hasError)
        model.send(.greeting)
        session.errors.last!(NSError(domain: "test", code: 1))
        await settle()
        assert(!model.isSending && model.hasError)
        model.send(.takePhoto)
        let sentCount = session.sent.count
        try await Task.sleep(for: .milliseconds(5200))
        // Allow the timeout task to be scheduled when builds are running concurrently.
        for _ in 0..<20 where model.isSending {
            try await Task.sleep(for: .milliseconds(100))
        }
        assert(!model.isSending && model.hasError, "A missing photo reply must release buttons")
        assert(session.sent.count == sentCount, "A timeout must not replay a camera or motor command")
        for enabled in [true, false, true, false] {
            model.setInteractionMode(enabled)
            let mode = try JSONDecoder().decode(InteractionModeCommand.self, from: session.sent.last!)
            let response = ShowcaseReply(id: mode.id, accepted: true, message: "모드 변경", interactionModeEnabled: enabled)
            session.replies.last!(try JSONEncoder().encode(response))
            await settle()
            assert(!model.isSending && model.interactionModeEnabled == enabled)
        }
        model.setInteractionMode(true)
        let rejectedMode = try JSONDecoder().decode(InteractionModeCommand.self, from: session.sent.last!)
        session.replies.last!(try JSONEncoder().encode(ShowcaseReply(id: rejectedMode.id,
            accepted: false, message: "전환 실패", interactionModeEnabled: false)))
        await settle()
        assert(!model.interactionModeEnabled && model.hasError,
            "A rejected route must restore the actual phone mode")
        model.session(session, didReceiveApplicationContext: ["interactionModeEnabled": true])
        await settle()
        assert(!model.interactionModeEnabled, "A delayed context must not undo the latest toggle")
        print("Watch photo checks passed: unlock, completion, late reply, cancellation, transport error, timeout")
    }
}
