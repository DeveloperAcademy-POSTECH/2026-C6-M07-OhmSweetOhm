import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class PetCamAudioViewModel: ObservableObject {
    @Published private(set) var isPushToTalkPressed = false
    @Published private(set) var microphoneState: PetCamMicrophoneState = .idle
    @Published private(set) var displayedText = ""
    @Published private(set) var isWalkRequested = false
    @Published private(set) var isYampacaCalled = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let audioEngine = AVAudioEngine()
    private var responseAudioPlayer: AVAudioPlayer?
    private var snackEatingAudioPlayer: AVAudioPlayer?
    private var searchingAudioPlayer: AVAudioPlayer?
    private var discoveryAudioPlayer: AVAudioPlayer?
    private var pettingAudioPlayer: AVAudioPlayer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var hasInputTap = false
    private var wantsToListen = false
    private var isListening = false
    private var isRequestingPermission = false
    private var isWalkTriggerEnabled = true
    private var isYampacaCallTriggerEnabled = true

    func beginPushToTalk() {
        guard microphoneState != .disabled,
              microphoneState != .analyzing else { return }
        guard !isPushToTalkPressed else { return }

        isPushToTalkPressed = true
        wantsToListen = true
        displayedText = ""

        Task {
            guard !isRequestingPermission else { return }
            isRequestingPermission = true
            let speechAllowed = await requestSpeechPermission()
            let microphoneAllowed = await requestMicrophonePermission()
            isRequestingPermission = false

            guard wantsToListen else { return }
            guard speechAllowed && microphoneAllowed else {
                displayedText = "설정에서 마이크와 음성 인식 권한을 허용해 주세요"
                wantsToListen = false
                isPushToTalkPressed = false
                microphoneState = .disabled
                return
            }

            startRecognition()
        }
    }

    func endPushToTalk() {
        guard isPushToTalkPressed else { return }
        isPushToTalkPressed = false
        wantsToListen = false

        if isListening {
            microphoneState = .analyzing
            finishRecognition()
        }
        processRecognizedText()
        resetMicrophoneStateAfterAnalysis()
    }

    func consumeWalkRequest() {
        isWalkRequested = false
    }

    func consumeYampacaCall() {
        isYampacaCalled = false
    }

    func playYampacaResponseSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            if responseAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaGreeting",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                responseAudioPlayer = try AVAudioPlayer(contentsOf: url)
                responseAudioPlayer?.prepareToPlay()
            }
            responseAudioPlayer?.currentTime = 0
            responseAudioPlayer?.play()
        } catch {
#if DEBUG
            print("양파카 응답 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playSnackEatingSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            if snackEatingAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaSnackEating",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                snackEatingAudioPlayer = try AVAudioPlayer(contentsOf: url)
                snackEatingAudioPlayer?.prepareToPlay()
            }
            snackEatingAudioPlayer?.currentTime = 0
            snackEatingAudioPlayer?.play()
        } catch {
#if DEBUG
            print("양파카 간식 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func startSearchingSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            if searchingAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaSearching",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                searchingAudioPlayer = try AVAudioPlayer(contentsOf: url)
                searchingAudioPlayer?.numberOfLoops = -1
                searchingAudioPlayer?.volume = 0.48
                searchingAudioPlayer?.prepareToPlay()
            }
            guard searchingAudioPlayer?.isPlaying != true else { return }
            searchingAudioPlayer?.currentTime = 0
            searchingAudioPlayer?.play()
        } catch {
#if DEBUG
            print("양파카 수색 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func stopSearchingSound() {
        searchingAudioPlayer?.stop()
        searchingAudioPlayer?.currentTime = 0
    }

    func playDiscoveryCelebrationSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            if discoveryAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaDiscovery",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                discoveryAudioPlayer = try AVAudioPlayer(contentsOf: url)
                discoveryAudioPlayer?.volume = 0.72
                discoveryAudioPlayer?.prepareToPlay()
            }
            discoveryAudioPlayer?.currentTime = 0
            discoveryAudioPlayer?.play()
        } catch {
#if DEBUG
            print("양파카 발견 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playPettingHappinessSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            if pettingAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaPettingHappy",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                pettingAudioPlayer = try AVAudioPlayer(contentsOf: url)
                pettingAudioPlayer?.volume = 0.72
                pettingAudioPlayer?.prepareToPlay()
            }
            pettingAudioPlayer?.currentTime = 0
            pettingAudioPlayer?.play()
        } catch {
#if DEBUG
            print("양파카 쓰다듬기 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func setYampacaCallTriggerEnabled(_ isEnabled: Bool) {
        isYampacaCallTriggerEnabled = isEnabled
        if !isEnabled {
            isYampacaCalled = false
        }
    }

    func setWalkTriggerEnabled(_ isEnabled: Bool) {
        isWalkTriggerEnabled = isEnabled
        if !isEnabled {
            isWalkRequested = false
        }
    }

    func resetInteraction() {
        isPushToTalkPressed = false
        wantsToListen = false
        finishRecognition()
        microphoneState = .idle
        displayedText = ""
        isYampacaCalled = false
        isYampacaCallTriggerEnabled = true
    }

    func stop() {
        isPushToTalkPressed = false
        wantsToListen = false
        isWalkRequested = false
        isYampacaCalled = false
        isYampacaCallTriggerEnabled = true
        tearDownRecognition()
        responseAudioPlayer?.stop()
        snackEatingAudioPlayer?.stop()
        discoveryAudioPlayer?.stop()
        pettingAudioPlayer?.stop()
        stopSearchingSound()
        microphoneState = .idle
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    private func startRecognition() {
        guard wantsToListen, recognizer?.isAvailable == true else {
            displayedText = "지금은 음성 인식을 사용할 수 없어요"
            wantsToListen = false
            isPushToTalkPressed = false
            microphoneState = .error
            return
        }

        tearDownRecognition()

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .record,
                mode: .measurement,
                options: [.duckOthers]
            )
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = [
                currentYampacaName,
                "산책",
                "산책 가자",
                "같이 걷자"
            ]
            recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0 else {
                tearDownRecognition()
                displayedText = "마이크를 시작할 수 없어요"
                wantsToListen = false
                isPushToTalkPressed = false
                microphoneState = .error
                return
            }

            inputNode.installTap(
                onBus: 0,
                bufferSize: 1_024,
                format: recordingFormat
            ) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            hasInputTap = true

            recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }

                    if let result {
                        self.displayedText = result.bestTranscription.formattedString
                        if self.processRecognizedText() {
                            self.wantsToListen = false
                            self.isPushToTalkPressed = false
                            self.microphoneState = .analyzing
                            self.finishRecognition()
                            self.resetMicrophoneStateAfterAnalysis()
                            return
                        }
                    }

                    if error != nil {
                        let wasExpectedCancellation = !self.wantsToListen
                        self.finishRecognition()
                        if !wasExpectedCancellation {
                            self.displayedText = "음성 인식 중 오류가 발생했어요"
                            self.isPushToTalkPressed = false
                            self.wantsToListen = false
                            self.microphoneState = .error
                        }
                    } else if result?.isFinal == true {
                        self.wantsToListen = false
                        self.finishRecognition()
                        self.microphoneState = .analyzing
                        self.processRecognizedText()
                        self.resetMicrophoneStateAfterAnalysis()
                    }
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            microphoneState = .listening
        } catch {
            tearDownRecognition()
            displayedText = "음성 인식을 시작하지 못했어요"
            wantsToListen = false
            isPushToTalkPressed = false
            microphoneState = .error
        }
    }

    private func resetMicrophoneStateAfterAnalysis() {
        guard microphoneState == .analyzing else { return }

        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard self?.microphoneState == .analyzing else { return }
            self?.microphoneState = .idle
        }
    }

    private func finishRecognition() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInputTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false

        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    @discardableResult
    private func processRecognizedText() -> Bool {
        let normalizedText = normalizedSpeechText(displayedText)
        let normalizedYampacaName = normalizedSpeechText(currentYampacaName)

        if isYampacaCallTriggerEnabled,
           !normalizedYampacaName.isEmpty,
           normalizedText.contains(normalizedYampacaName),
           !isYampacaCalled {
            isYampacaCalled = true
            return true
        }

        guard isWalkTriggerEnabled else { return false }

        let walkKeywordCount = normalizedText
            .components(separatedBy: "산책")
            .count - 1

        if walkKeywordCount >= 2, !isWalkRequested {
            isWalkRequested = true
            return true
        }
        return false
    }

    private var currentYampacaName: String {
        guard let savedName = UserDefaults.standard
            .string(forKey: OSOAppPreferences.yampacaNameKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !savedName.isEmpty
        else {
            return "양파카"
        }
        return savedName
    }

    private func normalizedSpeechText(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
        .filter { $0.isLetter || $0.isNumber }
    }

    private func tearDownRecognition() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInputTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }

        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
    }

    private func requestSpeechPermission() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        default:
            return false
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }
}
