import Combine
import Foundation
import UIKit
import SwiftUI
@preconcurrency import WatchConnectivity

/// Routes remote buttons through the product app's existing expression pipeline.
@MainActor
final class WatchRemoteReceiver: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var cancellationID = UUID()
    @Published private(set) var status = "워치 리모콘 연결 대기"
    var isEyeScreenActive = false {
        didSet {
            if !isEyeScreenActive {
                completeActivity()
                photoTask?.cancel()
                photoVoice.stop()
                eatingVoice.stop()
                showsCarrot = false
            }
        }
    }
    var onInteractionModeRequested: (@MainActor (Bool) async -> Bool)?
    @Published private(set) var isChangingMode = false
    var onPhotoVoiceActivity: (@MainActor (Bool) -> Void)?
    weak var photoStore: MemoryStore?
    weak var activeCamera: PersonTrackingController?
    @Published private(set) var showsPhotoReflection = false
    @Published private(set) var photoBlinkProgress: CGFloat = 0
    @Published private(set) var photoCaption: String?
    private var photoTask: Task<ShowcaseReply, Never>?
    private let photoVoice = IdleVoicePlayer()
    private let eatingVoice = IdleVoicePlayer()
    @Published private(set) var showsCarrot = false
    var isPlayingEatingSound: Bool { eatingVoice.isSpeaking }
    private let presentation: EmotionPresentationController
    private let device: DeviceConnectionManager
    private var gate = ShowcaseCommandGate()
    private var eyeScreenOwner: UUID?
    private var activeCommand: ShowcaseCommand?
    private var activityTask: Task<Void, Never>?
    var isRemoteAudioPlaying: (@MainActor () -> Bool)?

    private func completeActivity() {
        activityTask?.cancel()
        activityTask = nil
        guard let command = activeCommand else { return }
        activeCommand = nil
        let reply = ShowcaseReply(id: command.id, accepted: true,
            message: "\(command.button.title) · 완료", isExecuting: false)
        let session = WCSession.default
        if session.isReachable, let data = try? JSONEncoder().encode(reply) {
            session.sendMessageData(data, replyHandler: nil, errorHandler: { _ in })
        }
        publishInteractionMode()
    }

    private func beginActivity(_ command: ShowcaseCommand) {
        completeActivity()
        activeCommand = command
        publishInteractionMode()
        activityTask = Task { [weak self] in
            // Let audio callbacks and the expression sequence start first.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            while !Task.isCancelled {
                guard let self, self.activeCommand?.id == command.id else { return }
                let isRunning: Bool
                switch command.button {
                case .carrot: isRunning = self.showsCarrot
                case .takePhoto: isRunning = self.photoTask != nil
                default:
                    isRunning = self.presentation.isReacting || self.eatingVoice.isSpeaking
                        || (self.isRemoteAudioPlaying?() ?? false)
                }
                if !self.isEyeScreenActive || !isRunning {
                    self.completeActivity()
                    return
                }
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            }
        }
    }

    func claimEyeScreen(_ id: UUID) {
        eyeScreenOwner = id
        isEyeScreenActive = true
    }

    /// An outgoing screen must not tear down the incoming screen's shared state.
    @discardableResult
    func releaseEyeScreen(_ id: UUID) -> Bool {
        guard eyeScreenOwner == id else { return false }
        eyeScreenOwner = nil
        isEyeScreenActive = false
        activeCamera = nil
        onPhotoVoiceActivity = nil
        isRemoteAudioPlaying = nil
        return true
    }

    init(presentation: EmotionPresentationController, device: DeviceConnectionManager) {
        self.presentation = presentation
        self.device = device
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func publishInteractionMode() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        try? session.updateApplicationContext([
            "interactionModeEnabled": UserDefaults.standard.bool(forKey: AppPreferences.interactionModeKey)
        ])
    }

    private func receive(_ data: Data) async -> ShowcaseReply {
        if data.count < 2048,
           let command = try? JSONDecoder().decode(InteractionModeCommand.self, from: data) {
            let current = UserDefaults.standard.bool(forKey: AppPreferences.interactionModeKey)
            guard gate.accept(command) else {
                return ShowcaseReply(id: command.id, accepted: false, message: "만료되었거나 중복된 요청입니다",
                    interactionModeEnabled: current)
            }
            if let enabled = command.enabled {
                guard UIApplication.shared.applicationState == .active, isEyeScreenActive, photoTask == nil else {
                    return ShowcaseReply(id: command.id, accepted: false,
                        message: "양파카 눈 화면을 열고 촬영이 끝난 뒤 다시 눌러 주세요", interactionModeEnabled: current)
                }
                guard !isChangingMode, let changeMode = onInteractionModeRequested else {
                    return ShowcaseReply(id: command.id, accepted: false,
                        message: "모드를 전환하고 있어요. 잠시 후 다시 눌러 주세요", interactionModeEnabled: current)
                }
                isChangingMode = true
                defer { isChangingMode = false }
                completeActivity()
                let applied = await changeMode(enabled)
                guard applied else {
                    return ShowcaseReply(id: command.id, accepted: false,
                        message: "모드 전환을 완료하지 못했어요. 다시 눌러 주세요", interactionModeEnabled: current)
                }
                UserDefaults.standard.set(enabled, forKey: AppPreferences.interactionModeKey)
                publishInteractionMode()
                status = enabled ? "인터렉션 모드 켜짐" : "워치 전용 모드"
            }
            return ShowcaseReply(id: command.id, accepted: true,
                message: command.enabled == nil ? "모드 확인됨" : status,
                interactionModeEnabled: UserDefaults.standard.bool(forKey: AppPreferences.interactionModeKey),
                isExecuting: activeCommand != nil, activeCommandID: activeCommand?.id,
                activeButton: activeCommand?.button)
        }
        guard data.count < 2048,
              let command = try? JSONDecoder().decode(ShowcaseCommand.self, from: data) else {
            return ShowcaseReply(id: nil, accepted: false, message: "지원하지 않는 리모콘 요청입니다")
        }
        func reject(_ message: String) -> ShowcaseReply {
            status = message
            return ShowcaseReply(id: command.id, accepted: false, message: message)
        }
        if command.button == .pairingTest || command.button == .cancel {
            guard gate.accept(command) else { return reject("만료되었거나 중복된 요청입니다") }
            if command.button == .pairingTest {
                status = "페어링 테스트 성공 · iPhone 응답 확인"
                return ShowcaseReply(id: command.id, accepted: true, message: status)
            }
            completeActivity()
            photoTask?.cancel()
            photoVoice.stop()
            eatingVoice.stop()
            showsCarrot = false
            photoCaption = nil
            showsPhotoReflection = false
            photoBlinkProgress = 0
            cancellationID = UUID()
            presentation.cancelRemoteExpression()
            let bodyStopped = device.state.isReady && !device.isLegacyNFCConnection
                ? device.sendEmotion(.idle) : false
            status = bodyStopped ? "진행 중인 동작을 취소했어요" : "앱 동작 취소됨 · 기기 연결을 확인해 주세요"
            return ShowcaseReply(id: command.id, accepted: true, message: status)
        }
        guard isEyeScreenActive, UIApplication.shared.applicationState == .active else {
            return reject("양파카 앱에서 눈 화면을 열어 주세요")
        }
        guard !isChangingMode else { return reject("모드를 전환하고 있어요. 잠시 기다려 주세요") }
        guard photoTask == nil else { return reject("사진을 촬영하고 있어요. 잠시 기다려 주세요") }
        guard gate.accept(command) else {
            return reject("만료되었거나 중복된 요청입니다. 다시 눌러 주세요")
        }
        if command.button == .carrot {
            showsCarrot = true
            beginActivity(command)
            return ShowcaseReply(id: command.id, accepted: true, message: "눈에 당근을 띄웠어요", isExecuting: true)
        }
        if command.button == .eatingSound {
            showsCarrot = false
            let wasPlaying = eatingVoice.isSpeaking
            eatingVoice.playResource("YampacaSnackEating") { [weak self] active in
                self?.onPhotoVoiceActivity?(active)
            }
            let error = eatingVoice.lastError
            if !wasPlaying, eatingVoice.isSpeaking,
               device.state.isReady, !device.isLegacyNFCConnection {
                // Reuse the existing Nod choreography and its single BLE commit.
                // Start audio first so the Nod's ordinary voice cannot overlap it.
                presentation.presentRemoteExpression(.action(.nod))
            }
            if error == nil { beginActivity(command) }
            return ShowcaseReply(id: command.id, accepted: error == nil,
                                 message: error ?? "먹는 소리와 함께 고개를 끄덕여요", isExecuting: error == nil)
        }
        showsCarrot = false
        eatingVoice.stop()
        if command.button == .takePhoto {
            // A camera operation must not hold the WC reply (and every watch
            // button) until its animation, speech and file save have finished.
            photoTask = Task {
                let reply = await self.takePhoto(id: command.id)
                self.photoTask = nil
                self.status = reply.message
                let session = WCSession.default
                if session.isReachable, let data = try? JSONEncoder().encode(reply) {
                    session.sendMessageData(data, replyHandler: nil, errorHandler: { _ in })
                }
                return reply
            }
            beginActivity(command)
            status = "사진 촬영을 시작했어요"
            return ShowcaseReply(id: command.id, accepted: true, message: status, isExecuting: true)
        }
        guard device.state.isReady, !device.isLegacyNFCConnection else {
            return reject("양파카 앱에서 ESP32를 연결해 주세요")
        }
        guard let expression = command.button.expression else {
            return reject("지원하지 않는 동작입니다")
        }
        // The presenter commits eyes and invokes the app's existing BLE callback.
        // Never send a second body command directly from this receiver.
        presentation.presentRemoteExpression(expression)
        beginActivity(command)
        status = "워치 · \(command.button.title) 요청 수신"
        return ShowcaseReply(id: command.id, accepted: true, message: "\(command.button.title) · 요청 수신", isExecuting: true)
    }

    private func takePhoto(id: UUID) async -> ShowcaseReply {
        let ownsCamera = activeCamera == nil
        let camera = activeCamera ?? PersonTrackingController()
        func reply(_ accepted: Bool, _ message: String) -> ShowcaseReply {
            ShowcaseReply(id: id, accepted: accepted, message: message)
        }
        defer {
            photoVoice.stop()
            photoCaption = nil
            showsPhotoReflection = false
            photoBlinkProgress = 0
            camera.setReflectionEnabled(false)
            if ownsCamera { camera.stop() }
        }
        if ownsCamera { await camera.start() }
        do {
            let readyDeadline = ProcessInfo.processInfo.systemUptime + 12
            while !camera.canCaptureMemoryPhoto {
                try Task.checkCancellation()
                guard isEyeScreenActive, UIApplication.shared.applicationState == .active else {
                    return reply(false, "촬영이 취소됐어요")
                }
                if let message = camera.cameraMessage { return reply(false, message) }
                guard ProcessInfo.processInfo.systemUptime < readyDeadline else {
                    return reply(false, "카메라를 준비하지 못했어요. 다시 눌러 주세요")
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            camera.setReflectionEnabled(true)
            showsPhotoReflection = true
            photoCaption = "사진을 찍을게요"
            try await Task.sleep(for: .seconds(2))
            for number in [3, 2, 1] {
                try Task.checkCancellation()
                guard isEyeScreenActive, UIApplication.shared.applicationState == .active,
                      camera.canCaptureMemoryPhoto else { return reply(false, "촬영이 취소됐어요") }
                photoCaption = String(number)
                try await Task.sleep(for: .seconds(1))
            }
            try Task.checkCancellation()
            guard isEyeScreenActive, UIApplication.shared.applicationState == .active else {
                return reply(false, "촬영이 취소됐어요")
            }
            withAnimation(.easeIn(duration: 0.12)) { photoBlinkProgress = 1 }
            try await Task.sleep(for: .milliseconds(150))
            try Task.checkCancellation()
            guard isEyeScreenActive, UIApplication.shared.applicationState == .active,
                  camera.canCaptureMemoryPhoto else { return reply(false, "촬영이 취소됐어요") }
            var photo: Data?
            let deadline = ProcessInfo.processInfo.systemUptime + 1.5
            camera.captureMemoryPhoto(before: deadline) { photo = $0 }
            while photo == nil, ProcessInfo.processInfo.systemUptime < deadline {
                try await Task.sleep(for: .milliseconds(30))
            }
            try Task.checkCancellation()
            guard isEyeScreenActive, UIApplication.shared.applicationState == .active,
                  let photo else { return reply(false, "사진을 찍지 못했어요. 다시 눌러 주세요") }
            let filename = try MemoryPhotoStorage.save(photo)
            guard let photoStore,
                  photoStore.recordSession(AttachedObservationTranscript().draft(), photoFilename: filename) else {
                MemoryPhotoStorage.remove(filename)
                return reply(false, "사진을 저장하지 못했어요")
            }
            #if PHOTO_QR_AUTO_UPLOAD
            PhotoQRUploadService.shared.enqueueCapturedPhoto(photo, captureID: id)
            #endif
            photoCaption = "찰칵!"
            photoVoice.playResource("YampacaIdle_paka") { [weak self] active in
                self?.onPhotoVoiceActivity?(active)
            }
            showsPhotoReflection = false
            camera.setReflectionEnabled(false)
            try await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.18)) { photoBlinkProgress = 0 }
            try await Task.sleep(for: .seconds(1))
            return reply(true, "사진을 찍었어요")
        } catch is CancellationError { return reply(false, "촬영이 취소됐어요") }
        catch { return reply(false, "사진을 저장하지 못했어요") }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data,
                             replyHandler: @escaping (Data) -> Void) {
        Task { @MainActor [weak self] in
            let reply = await self?.receive(data)
                ?? ShowcaseReply(id: nil, accepted: false, message: "양파카 앱을 다시 열어 주세요")
            if let result = try? JSONEncoder().encode(reply) { replyHandler(result) }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            self?.status = failed ? "워치 연결을 확인해 주세요" : "워치 리모콘 준비됨"
            if !failed { self?.publishInteractionMode() }
        }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
