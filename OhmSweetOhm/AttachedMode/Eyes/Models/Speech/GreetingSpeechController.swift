// GreetingSpeechController.swift
// 마이크 입력을 Apple Speech에 전달하고 실시간 문자·발화 결과·말하는 상태를 알립니다.
// 권한 요청 → 오디오 준비 → 인식 시작 순서로 동작하며, 이름 변경 시 새 이름을 인식 보조 목록에 반영합니다.
// generation은 인식 회차입니다. 취소된 인식 결과가 뒤늦게 도착해도 현재 상태를 바꾸지 못하도록 검사합니다.
// Task와 weak self는 인식 재시작·권한 창·화면 종료가 겹칠 때 작업을 안전하게 정리하기 위해 필요합니다.

import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class GreetingSpeechController: ObservableObject {
    @Published private(set) var message: String?
    @Published private(set) var isListening = false
    @Published private(set) var recognizedText = ""
    @Published private(set) var isUserSpeaking = false
    @Published private(set) var completionStatus = "발화 입력 대기"
    private var voiceActivity = VoiceActivityDetector()
    private(set) var captureTiming = SpeechCaptureTiming(startedAt: nil, endedAt: nil)
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let engine = AVAudioEngine()
    private let audioInput = SpeechAudioInput()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var restartTask: Task<Void, Never>?
    private var permissionTask: Task<Bool, Never>?
    private var hasTap = false
    private var tapFormat: AVAudioFormat?
    private var ownsAudioSession = false
    private var isActive = false
    private var isInterrupted = false
    private var isPetVocalizing = false
    private var generation = 0
    private var retryCount = 0
    private var keywordCount = 0
    private var prefersOnDeviceRecognition = true
    private var onWord: (@MainActor (TimeInterval) -> Void)?
    private var onUtterance: (@MainActor (String, Bool, UInt64) -> Void)?
    private var onTranscriptChanged: (@MainActor (String, UInt64) -> Void)?
    private var onVoiceActivity: (@MainActor (Bool) -> Void)?
    private var utteranceTask: Task<Void, Never>?
    private var commitUtteranceTask: Task<Void, Never>?
    private var lastSubmittedUtterance: String?
    private var lastSubmissionWasFinal = false
    private(set) var utteranceID: UInt64 = 0
    private var utteranceBuffer = SpeechUtteranceBuffer()
    private var latestTranscript = ""
    private var lastTranscriptChangedAt: TimeInterval = 0
    private var interruptionObserver: NSObjectProtocol?

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let began = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                == AVAudioSession.InterruptionType.began.rawValue
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                self.isInterrupted = began
                self.generation += 1
                self.restartTask?.cancel()
                self.tearDownRecognition()
                if began { self.message = "통화가 끝나면 인사말 듣기를 다시 시작해요" }
                else { self.beginRecognition() }
            }
        }
    }

    func start(
        onWord: @escaping @MainActor (TimeInterval) -> Void,
        onUtterance: @escaping @MainActor (String, Bool, UInt64) -> Void = { _, _, _ in },
        onTranscriptChanged: @escaping @MainActor (String, UInt64) -> Void = { _, _ in },
        onVoiceActivity: @escaping @MainActor (Bool) -> Void = { _ in }
    ) async {
        stop()
        guard !Task.isCancelled else { return }
        let token = generation
        message = nil
        recognizedText = ""
        if permissionTask == nil {
            // Permission prompts can make scenePhase inactive. Keep a single
            // permission request alive across that stop/start cycle.
            permissionTask = Task { await Self.requestPermissions() }
        }
        let allowed = await permissionTask!.value
        guard generation == token, !Task.isCancelled else { return }
        permissionTask = nil
        guard allowed else {
            message = "인사말을 들으려면 설정에서 마이크와 음성 인식 접근을 허용해주세요"
            return
        }
        isActive = true
        isInterrupted = false
        retryCount = 0
        prefersOnDeviceRecognition = true
        self.onWord = onWord
        self.onUtterance = onUtterance
        self.onTranscriptChanged = onTranscriptChanged
        self.onVoiceActivity = onVoiceActivity
        beginRecognition()
    }

    func stop() {
        isActive = false
        isPetVocalizing = false
        generation += 1
        restartTask?.cancel()
        restartTask = nil
        updateVoiceActivity(false)
        onVoiceActivity = nil
        onWord = nil
        onUtterance = nil
        onTranscriptChanged = nil
        tearDownRecognition()
        if ownsAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            ownsAudioSession = false
        }
    }

    func refreshPetName() {
        guard isActive, !isInterrupted, !isPetVocalizing else { return }
        restartTask?.cancel()
        beginRecognition()
    }

    private func beginRecognition(keepingCaptureRunning: Bool = false) {
        guard isActive, !isInterrupted, !isPetVocalizing else { return }
        generation += 1
        let token = generation
        let canReuseCapture = keepingCaptureRunning && hasTap && engine.isRunning
            && tapFormat?.isEqual(engine.inputNode.outputFormat(forBus: 0)) == true
        tearDownRecognition(keepingCaptureRunning: canReuseCapture)
        guard let recognizer, recognizer.isAvailable else {
            scheduleRestart(isFailure: true)
            return
        }
        do {
            try LandscapeAudioSession.prepare()
            ownsAudioSession = true
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            let petName = AppPreferences.petName()
            request.contextualStrings = [petName, "양파카", "오소", "궁디팡팡", "궁디 팡팡", "안녕", "안녕하세요", "하이", "바이바이", "헬로", "hello", "hi",
                                         "같이 놀자", "잘했어", "귀엽다", "고마워", "이리 와", "오늘은 못 놀아", "윙크", "윙크해줘", "워", "워어", "어흥"]
            request.requiresOnDeviceRecognition = prefersOnDeviceRecognition && recognizer.supportsOnDeviceRecognition
            self.request = request
            keywordCount = 0
            utteranceBuffer.reset()
            latestTranscript = ""
            lastSubmittedUtterance = nil
            lastSubmissionWasFinal = false
            utteranceID &+= 1
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                scheduleRestart(isFailure: true)
                return
            }
            audioInput.route(to: request, generation: token)
            if !hasTap {
                input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, audioInput] buffer, _ in
                    guard let token = audioInput.append(buffer) else { return }
                    // Consume samples on the audio callback; only numbers cross to
                    // the main actor. Never retain the engine's reusable buffer.
                    guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
                    var energy: Double = 0
                    let samples = channels[0]
                    for frame in 0 ..< Int(buffer.frameLength) {
                        let sample = Double(samples[frame * buffer.stride])
                        energy += sample * sample
                    }
                    let level = 10 * log10(max(energy / Double(buffer.frameLength), 1e-12))
                    let observedAt = ProcessInfo.processInfo.systemUptime
                    Task { @MainActor [weak self] in
                        guard let self, self.isActive, self.generation == token, !self.isPetVocalizing else { return }
                        let change = self.voiceActivity.receive(decibels: level, at: observedAt)
                        if self.voiceActivity.isSpeaking || self.captureTiming.startedAt != nil {
                            self.captureTiming = SpeechCaptureTiming(
                                startedAt: self.captureTiming.startedAt ?? self.voiceActivity.detectedSpeechStart,
                                endedAt: self.voiceActivity.detectedSpeechEnd)
                        }
                        if let speaking = change {
                            LatencyAudit.record(speaking ? "voice_start" : "voice_end",
                                at: (speaking ? self.voiceActivity.detectedSpeechStart : self.voiceActivity.detectedSpeechEnd) ?? observedAt,
                                utterance: self.utteranceID)
                            self.updateVoiceActivity(speaking)
                        }
                    }
                }
                hasTap = true
                tapFormat = format
            }
            let audioStartTime = ProcessInfo.processInfo.systemUptime
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            LatencyAudit.record("recognition_started", utterance: utteranceID)
            isListening = true
            message = nil
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString ?? ""
                var maximumGreetingCount = 0
                if let result {
                    for transcription in result.transcriptions {
                        let greetingCount = GreetingRule.keywordCount(in: transcription.formattedString)
                        maximumGreetingCount = max(maximumGreetingCount, greetingCount)
                    }
                }
                let count = maximumGreetingCount
                let greetingSegment = result?.bestTranscription.segments.last {
                    GreetingRule.keywordCount(in: $0.substring) > 0
                }
                // Partial results may contain zero/unsettled segment timing.
                // Treat a newly added partial keyword as fresh; use audio timing
                // only after the recognizer has finalized the utterance.
                let wordTime: TimeInterval
                if result?.isFinal == true, let greetingSegment, greetingSegment.duration > 0 {
                    wordTime = audioStartTime + greetingSegment.timestamp + greetingSegment.duration
                } else {
                    wordTime = ProcessInfo.processInfo.systemUptime
                }
                let hasResult = result != nil
                let finished = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor [weak self] in
                    guard let self, self.isActive, self.generation == token else { return }
                    if hasResult, self.recognizedText != text { self.recognizedText = text }
                    if hasResult, !text.isEmpty, self.latestTranscript != text {
                        LatencyAudit.record("transcript", utterance: self.utteranceID)
                        self.latestTranscript = text
                        self.lastTranscriptChangedAt = ProcessInfo.processInfo.systemUptime
                        self.completionStatus = "발화 확정 대기 · 새 전사 이후 0.5초 대기"
                        self.lastSubmittedUtterance = nil
                        if let preview = self.utteranceBuffer.preview(text) {
                            self.onTranscriptChanged?(preview, self.utteranceID)
                        }
                        self.scheduleUtterance(generation: token)
                    }
                    // A partial transcript repeats previous words. Emit only for
                    // a newly added greeting, not every recognition callback.
                    if count > self.keywordCount {
                        self.keywordCount = count
                        self.onWord?(min(wordTime, ProcessInfo.processInfo.systemUptime))
                    }
                    if hasResult { self.retryCount = 0 }
                    if failed {
                        // Supporting on-device recognition doesn't guarantee its
                        // language assets are ready. Retry using normal Speech.
                        self.prefersOnDeviceRecognition = false
                    }
                    if finished && !failed {
                        // Speech의 final도 앱의 0.5초 무발화 경계를 통과한 뒤 전달한다.
                        self.scheduleUtterance(generation: token, restartAfterCommit: true)
                    } else if failed {
                        self.deliverUtterance()
                        self.scheduleRestart(isFailure: failed)
                    }
                }
            }
            // Renew bounded recognition sessions while the attached screen stays open.
            restartTask?.cancel()
            restartTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
                guard let self, self.isActive, self.generation == token else { return }
                self.deliverUtterance()
                self.beginRecognition()
            }
        } catch {
            scheduleRestart(isFailure: true)
        }
    }

    private func scheduleRestart(isFailure: Bool) {
        LatencyAudit.record(isFailure ? "recognition_retry" : "recognition_final_restart", utterance: utteranceID)
        generation += 1
        let token = generation
        tearDownRecognition()
        restartTask?.cancel()
        if isFailure {
            retryCount += 1
            message = "인사말 듣기를 다시 연결하는 중이에요"
        }
        let delay: TimeInterval
        if isFailure {
            delay = min(Double(retryCount), 5)
        } else {
            delay = 0.2
        }
        restartTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, self.isActive, !self.isInterrupted, self.generation == token else { return }
            self.beginRecognition()
        }
    }

    /// Discard speaker audio, but reuse the running microphone and installed tap.
    func setPetVocalizing(_ vocalizing: Bool) {
        guard isPetVocalizing != vocalizing else { return }
        isPetVocalizing = vocalizing
        guard isActive else { return }
        if vocalizing {
            generation += 1
            restartTask?.cancel()
            restartTask = nil
            tearDownRecognition(keepingCaptureRunning: true)
        } else if !isInterrupted {
            beginRecognition(keepingCaptureRunning: true)
        }
    }

    private func tearDownRecognition(keepingCaptureRunning: Bool = false) {
        audioInput.mute()
        voiceActivity = VoiceActivityDetector()
        captureTiming = SpeechCaptureTiming(startedAt: nil, endedAt: nil)
        updateVoiceActivity(false)
        utteranceTask?.cancel()
        utteranceTask = nil
        commitUtteranceTask?.cancel()
        commitUtteranceTask = nil
        if !keepingCaptureRunning {
            engine.stop()
            if hasTap { engine.inputNode.removeTap(onBus: 0); hasTap = false }
            tapFormat = nil
        }
        request?.endAudio()
        request = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        if isListening { isListening = false }
    }

    private func updateVoiceActivity(_ speaking: Bool) {
        guard isUserSpeaking != speaking else { return }
        isUserSpeaking = speaking
        onVoiceActivity?(speaking)
    }

    private func scheduleUtterance(generation token: Int, restartAfterCommit: Bool = false) {
        utteranceTask?.cancel()
        commitUtteranceTask?.cancel()
        utteranceTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard let self, self.isActive, self.generation == token else { return }
            if let text = self.utteranceBuffer.preview(self.latestTranscript) {
                self.submitUtterance(text, isFinal: false)
            }
        }
        // Keep the full evolving phrase available for corrections/negations.
        // Previewing early must not commit a prefix and turn its continuation
        // into a context-free fragment.
        commitUtteranceTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isActive, self.generation == token else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let state = self.completionState(force: restartAfterCommit, at: now)
                if state == .waitingForTranscript || state == .waitingForVoice {
                    let waitingStatus = state == .waitingForTranscript
                        ? "발화 확정 대기 · 새 전사 이후 0.5초 대기"
                        : "발화 확정 대기 · 음성 감지 지속, 완성된 전사 1.5초 고정 시 확정"
                    if self.completionStatus != waitingStatus { self.completionStatus = waitingStatus }
                    let delay = state == .waitingForTranscript
                        ? max(0.02, SpeechCompletionPolicy.quietInterval - (now - self.lastTranscriptChangedAt)) : 0.1
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    continue
                }
                let committed = self.deliverUtterance(force: restartAfterCommit)
                if restartAfterCommit {
                    self.scheduleRestart(isFailure: false)
                } else if let committed, SpeechPhrasePolicy.isWinkRequest(committed) || SpeechPhrasePolicy.isOfferhandRequest(committed) {
                    // Renew recognition so repeated identical commands get a new ID.
                    LatencyAudit.record("wink_recognition_renew", utterance: self.utteranceID)
                    self.beginRecognition()
                }
                return
            }
        }
    }

    @discardableResult
    private func deliverUtterance(force: Bool = false) -> String? {
        let state = completionState(force: force, at: ProcessInfo.processInfo.systemUptime)
        guard state == .ready || state == .transcriptFallback else { return nil }
        guard let preview = utteranceBuffer.preview(latestTranscript),
              force || SpeechPhrasePolicy.canCommit(preview)
                || SpeechPhrasePolicy.canInterpretDuringSpeech(preview) else {
            completionStatus = "발화 확정 보류 · 미완성 어미 또는 새 전사 없음"
            return nil
        }
        if state == .transcriptFallback {
            // 배경음일 수 있는 마지막 VAD 시각을 실제 말끝 지연으로 표시하지 않는다.
            captureTiming = SpeechCaptureTiming(startedAt: captureTiming.startedAt, endedAt: nil)
            voiceActivity = VoiceActivityDetector()
            updateVoiceActivity(false)
            completionStatus = "발화 확정 · 전사 1.5초 고정으로 음성 감지 대기 우회"
            LatencyAudit.record("speech_commit_transcript_fallback", utterance: utteranceID)
        } else {
            completionStatus = "발화 확정 · 0.5초 무발화 경계 통과"
        }
        if let text = utteranceBuffer.take(latestTranscript) {
            submitUtterance(text, isFinal: true)
            captureTiming = SpeechCaptureTiming(startedAt: nil, endedAt: nil)
            lastSubmittedUtterance = nil
            lastSubmissionWasFinal = false
            utteranceID &+= 1
            return text
        }
        return nil
    }

    private func completionState(force: Bool, at time: TimeInterval) -> SpeechCompletionPolicy.State {
        let preview = utteranceBuffer.preview(latestTranscript)
        return SpeechCompletionPolicy.state(lastTranscriptAt: lastTranscriptChangedAt,
            lastVoiceAt: voiceActivity.detectedSpeechEnd, isSpeaking: isUserSpeaking,
            canCommit: preview.map { force || SpeechPhrasePolicy.canCommit($0) } ?? false, at: time)
    }

    private func submitUtterance(_ text: String, isFinal: Bool) {
        guard text != lastSubmittedUtterance || (isFinal && !lastSubmissionWasFinal) else { return }
        lastSubmittedUtterance = text
        lastSubmissionWasFinal = isFinal
        if SpeechPhrasePolicy.isWinkRequest(text) {
            LatencyAudit.record(isFinal ? "wink_speech_final" : "wink_speech_partial", utterance: utteranceID)
        }
        onUtterance?(text, isFinal, utteranceID)
    }

    private static func requestPermissions() async -> Bool {
        let speechAllowed: Bool
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speechAllowed = true
        case .notDetermined:
            speechAllowed = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
        default: speechAllowed = false
        }
        guard speechAllowed else { return false }
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
            }
        default: return false
        }
    }

    deinit {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        restartTask?.cancel()
        utteranceTask?.cancel()
        commitUtteranceTask?.cancel()
    }
}
