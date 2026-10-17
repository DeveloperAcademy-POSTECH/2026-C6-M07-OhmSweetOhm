import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class PetCamAudioViewModel: ObservableObject {
    @Published private(set) var isPushToTalkPressed = false
    @Published private(set) var microphoneState: PetCamMicrophoneState = .idle {
        didSet {
            if microphoneState == .error, oldValue != .error {
                OSOTestEventStore.shared.record("speech_failed", outcome: "audio_or_recognition_error")
            }
        }
    }
    @Published private(set) var displayedText = ""
    @Published private(set) var isWalkRequested = false
    @Published private(set) var isYampacaCalled = false
    @Published private(set) var isHandCommandHeard = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let audioEngine = AVAudioEngine()
    private let reactionAudioEngine = AVAudioEngine()
    private let callFallAudioNode = AVAudioPlayerNode()
    private let callApproachAudioNode = AVAudioPlayerNode()
    private let snackAnticipationAudioNode = AVAudioPlayerNode()
    private let snackLoveAudioNode = AVAudioPlayerNode()
    private let trainingClapAudioNode = AVAudioPlayerNode()
    private let handRequestAudioNode = AVAudioPlayerNode()
    private let handSniffAudioNode = AVAudioPlayerNode()
    private var isCallFallAudioConfigured = false
    private var isCallApproachAudioConfigured = false
    private var isSnackAnticipationAudioConfigured = false
    private var isSnackLoveAudioConfigured = false
    private var isTrainingClapAudioConfigured = false
    private var isHandRequestAudioConfigured = false
    private var isHandSniffAudioConfigured = false
    private var responseAudioPlayer: AVAudioPlayer?
    private var snackEatingAudioPlayer: AVAudioPlayer?
    private var searchingAudioPlayer: AVAudioPlayer?
    private var discoveryAudioPlayer: AVAudioPlayer?
    private var pettingAudioPlayer: AVAudioPlayer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var analysisTimeoutTask: Task<Void, Never>?
    private var hasInputTap = false
    private var wantsToListen = false
    private var isListening = false
    private var isRequestingPermission = false
    private var recognitionGeneration = 0
    private var activeYampacaName = "양파카"
    private var latestRecognitionCandidates: [String] = []
    private var isWalkTriggerEnabled = true
    private var isYampacaCallTriggerEnabled = true
    private var isHandCommandTriggerEnabled = false
    private var committedWalkKeywordCount = 0
    private var currentRecognitionWalkKeywordCount = 0

    func refreshPermissions() {
        if microphoneState == .disabled,
           SFSpeechRecognizer.authorizationStatus() == .authorized,
           AVAudioApplication.shared.recordPermission == .granted {
            microphoneState = .idle
            displayedText = ""
        }
    }

    func beginPushToTalk() {
        refreshPermissions()
        guard microphoneState != .disabled,
              microphoneState != .analyzing else { return }
        guard !isPushToTalkPressed else { return }

        analysisTimeoutTask?.cancel()
        recognitionGeneration &+= 1
        let generation = recognitionGeneration
        isPushToTalkPressed = true
        wantsToListen = true
        displayedText = ""
        latestRecognitionCandidates = []
        currentRecognitionWalkKeywordCount = 0

        // The common case should not wait for a new Task and two permission awaits.
        if SFSpeechRecognizer.authorizationStatus() == .authorized,
           AVAudioApplication.shared.recordPermission == .granted {
            Task { @MainActor [weak self] in
                guard let self,
                      generation == recognitionGeneration,
                      wantsToListen else { return }
                startRecognition(generation: generation)
            }
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            while isRequestingPermission {
                try? await Task.sleep(for: .milliseconds(50))
                guard generation == recognitionGeneration,
                      wantsToListen else { return }
            }

            guard generation == recognitionGeneration,
                  wantsToListen else { return }
            isRequestingPermission = true
            let speechAllowed = await requestSpeechPermission()
            let microphoneAllowed = await requestMicrophonePermission()
            isRequestingPermission = false

            guard generation == recognitionGeneration,
                  wantsToListen else { return }
            guard speechAllowed && microphoneAllowed else {
                OSOTestEventStore.shared.record("permission_denied", outcome: "audio")
                displayedText = "설정에서 마이크와 음성 인식 권한을 허용해 주세요"
                wantsToListen = false
                isPushToTalkPressed = false
                microphoneState = .disabled
                return
            }

            startRecognition(generation: generation)
        }
    }

    func endPushToTalk() {
        guard isPushToTalkPressed else { return }
        isPushToTalkPressed = false
        wantsToListen = false

        if isListening {
            microphoneState = .analyzing
            stopAudioCapture()
            if processRecognizedText() {
                completeRecognition(generation: recognitionGeneration)
            } else {
                scheduleAnalysisTimeout(generation: recognitionGeneration)
            }
        } else {
            processRecognizedText()
        }
    }

    func consumeWalkRequest() {
        isWalkRequested = false
    }

    func consumeYampacaCall() {
        isYampacaCalled = false
    }

    func consumeHandCommand() {
        isHandCommandHeard = false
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

    func playYampacaCallApproachSound() {
        let voice = Int.random(in: 0..<3)
        guard voice != 0 else {
            callApproachAudioNode.stop()
            playYampacaResponseSound()
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeCallApproachBuffer(
                format: format,
                doubleBark: voice == 1
            ) else { return }

            if !isCallApproachAudioConfigured {
                reactionAudioEngine.attach(callApproachAudioNode)
                reactionAudioEngine.connect(
                    callApproachAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isCallApproachAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }

            responseAudioPlayer?.stop()
            callApproachAudioNode.stop()
            callApproachAudioNode.scheduleBuffer(buffer, at: nil)
            callApproachAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 호출 울음소리를 재생하지 못했습니다: \(error)")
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

    func playSnackLoveSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeSnackLoveBuffer(format: format) else { return }

            if !isSnackLoveAudioConfigured {
                reactionAudioEngine.attach(snackLoveAudioNode)
                reactionAudioEngine.connect(
                    snackLoveAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isSnackLoveAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }
            snackLoveAudioNode.stop()
            snackLoveAudioNode.scheduleBuffer(buffer, at: nil)
            snackLoveAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 간식 감사 울음소리를 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playTrainingClapSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeTrainingClapBuffer(format: format) else { return }

            if !isTrainingClapAudioConfigured {
                reactionAudioEngine.attach(trainingClapAudioNode)
                reactionAudioEngine.connect(
                    trainingClapAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isTrainingClapAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }
            trainingClapAudioNode.stop()
            trainingClapAudioNode.scheduleBuffer(buffer, at: nil)
            trainingClapAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 훈련 박수소리를 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playSnackAnticipationSound() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeSnackAnticipationBuffer(format: format) else { return }
            if !isSnackAnticipationAudioConfigured {
                reactionAudioEngine.attach(snackAnticipationAudioNode)
                reactionAudioEngine.connect(
                    snackAnticipationAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isSnackAnticipationAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }
            snackAnticipationAudioNode.stop()
            snackAnticipationAudioNode.scheduleBuffer(buffer, at: nil)
            snackAnticipationAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 간식 기대 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playHandRequestSound() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeHandRequestBuffer(format: format) else { return }
            if !isHandRequestAudioConfigured {
                reactionAudioEngine.attach(handRequestAudioNode)
                reactionAudioEngine.connect(
                    handRequestAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isHandRequestAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }
            handRequestAudioNode.stop()
            handRequestAudioNode.scheduleBuffer(buffer, at: nil)
            handRequestAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 손 요청 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func playHandSniffSound() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: 44_100,
                channels: 1
            ), let buffer = makeHandSniffBuffer(format: format) else { return }
            if !isHandSniffAudioConfigured {
                reactionAudioEngine.attach(handSniffAudioNode)
                reactionAudioEngine.connect(
                    handSniffAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isHandSniffAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }
            handSniffAudioNode.stop()
            handSniffAudioNode.scheduleBuffer(buffer, at: nil)
            handSniffAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 킁킁 효과음을 재생하지 못했습니다: \(error)")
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

    func playCallFallWhimperSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(
                .ambient,
                mode: .default,
                options: [.mixWithOthers]
            )
            try audioSession.setActive(true)

            let sampleRate = 44_100.0
            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: sampleRate,
                channels: 1
            ), let buffer = makeCallFallWhimperBuffer(format: format) else {
                return
            }

            if !isCallFallAudioConfigured {
                reactionAudioEngine.attach(callFallAudioNode)
                reactionAudioEngine.connect(
                    callFallAudioNode,
                    to: reactionAudioEngine.mainMixerNode,
                    format: format
                )
                isCallFallAudioConfigured = true
            }
            if !reactionAudioEngine.isRunning {
                reactionAudioEngine.prepare()
                try reactionAudioEngine.start()
            }

            callFallAudioNode.stop()
            callFallAudioNode.scheduleBuffer(buffer, at: nil)
            callFallAudioNode.play()
        } catch {
#if DEBUG
            print("양파카 넘어짐 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func setYampacaCallTriggerEnabled(_ isEnabled: Bool) {
        isYampacaCallTriggerEnabled = isEnabled
        if !isEnabled {
            isYampacaCalled = false
        }
    }

    func setHandCommandTriggerEnabled(_ isEnabled: Bool) {
        isHandCommandTriggerEnabled = isEnabled
        if !isEnabled {
            isHandCommandHeard = false
        }
    }

    func setWalkTriggerEnabled(_ isEnabled: Bool) {
        isWalkTriggerEnabled = isEnabled
        if !isEnabled {
            isWalkRequested = false
            resetWalkKeywordSequence()
        }
    }

    func resetInteraction() {
        recognitionGeneration &+= 1
        analysisTimeoutTask?.cancel()
        isPushToTalkPressed = false
        wantsToListen = false
        finishRecognition()
        microphoneState = .idle
        displayedText = ""
        isYampacaCalled = false
        isHandCommandHeard = false
        isHandCommandTriggerEnabled = false
        isYampacaCallTriggerEnabled = true
        resetWalkKeywordSequence()
    }

    func stop() {
        recognitionGeneration &+= 1
        analysisTimeoutTask?.cancel()
        isPushToTalkPressed = false
        wantsToListen = false
        isWalkRequested = false
        isYampacaCalled = false
        isHandCommandHeard = false
        isHandCommandTriggerEnabled = false
        isYampacaCallTriggerEnabled = true
        resetWalkKeywordSequence()
        tearDownRecognition()
        responseAudioPlayer?.stop()
        snackEatingAudioPlayer?.stop()
        discoveryAudioPlayer?.stop()
        pettingAudioPlayer?.stop()
        callFallAudioNode.stop()
        callApproachAudioNode.stop()
        snackAnticipationAudioNode.stop()
        snackLoveAudioNode.stop()
        trainingClapAudioNode.stop()
        handRequestAudioNode.stop()
        handSniffAudioNode.stop()
        reactionAudioEngine.stop()
        stopSearchingSound()
        microphoneState = .idle
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    private func startRecognition(generation: Int) {
        guard generation == recognitionGeneration,
              wantsToListen,
              recognizer?.isAvailable == true else {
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
            activeYampacaName = currentYampacaName
            var contextualStrings = [
                activeYampacaName,
                "\(activeYampacaName)아",
                "\(activeYampacaName)야",
                "\(activeYampacaName) 이리 와",
                "\(activeYampacaName) 여기 와",
                "산책",
                "산책 가자",
                "같이 걷자"
            ]
            if isHandCommandTriggerEnabled {
                contextualStrings += ["손", "손 줘", "손 내밀어", "손 내밀어 줘"]
            }
            request.contextualStrings = Array(Set(contextualStrings))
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

            // Start capturing before creating the recognition task. Buffers are
            // appended to the request even while Speech is starting up.
            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            microphoneState = .listening

            recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self,
                          generation == self.recognitionGeneration else { return }

                    if let result {
                        self.displayedText = result.bestTranscription.formattedString
                        self.updateRecognitionCandidates(from: result)
                        if self.processRecognizedText() {
                            self.wantsToListen = false
                            self.isPushToTalkPressed = false
                            self.microphoneState = .analyzing
                            self.completeRecognition(generation: generation)
                            return
                        }
                    }

                    if error != nil {
                        let wasExpectedCancellation = !self.wantsToListen
                            || self.microphoneState == .analyzing
                        if wasExpectedCancellation {
                            self.completeRecognition(generation: generation)
                        } else {
                            self.recognitionGeneration &+= 1
                            self.finishRecognition()
                            self.displayedText = "음성 인식 중 오류가 발생했어요"
                            self.isPushToTalkPressed = false
                            self.wantsToListen = false
                            self.microphoneState = .error
                        }
                    } else if result?.isFinal == true {
                        self.wantsToListen = false
                        self.isPushToTalkPressed = false
                        self.microphoneState = .analyzing
                        self.processRecognizedText()
                        self.completeRecognition(generation: generation)
                    }
                }
            }

        } catch {
            recognitionGeneration &+= 1
            tearDownRecognition()
            displayedText = "음성 인식을 시작하지 못했어요"
            wantsToListen = false
            isPushToTalkPressed = false
            microphoneState = .error
        }
    }

    private func scheduleAnalysisTimeout(generation: Int) {
        analysisTimeoutTask?.cancel()
        analysisTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1_100))
            guard !Task.isCancelled,
                  let self,
                  generation == recognitionGeneration,
                  microphoneState == .analyzing else { return }
            processRecognizedText()
            completeRecognition(generation: generation)
        }
    }

    private func completeRecognition(generation: Int) {
        guard generation == recognitionGeneration else { return }
        commitCurrentWalkKeywords()
        analysisTimeoutTask?.cancel()
        analysisTimeoutTask = nil
        recognitionGeneration &+= 1
        finishRecognition()
        resetMicrophoneStateAfterAnalysis()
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

    private func stopAudioCapture() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInputTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }
        recognitionRequest?.endAudio()
        isListening = false

        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    @discardableResult
    private func processRecognizedText() -> Bool {
        let normalizedText = normalizedSpeechText(displayedText)
        let normalizedYampacaName = normalizedSpeechText(activeYampacaName)
        let recognitionCandidates = latestRecognitionCandidates.isEmpty
            ? [displayedText]
            : latestRecognitionCandidates

        if isHandCommandTriggerEnabled,
           !isHandCommandHeard,
           ["손", "손줘", "손내밀어", "손내밀어줘",
            "\(normalizedYampacaName)손", "\(normalizedYampacaName)손줘"]
            .contains(normalizedText) {
            isHandCommandHeard = true
            return true
        }

        if isYampacaCallTriggerEnabled,
           !normalizedYampacaName.isEmpty,
           recognitionCandidates.contains(where: {
               isYampacaNameMatch(
                   candidate: $0,
                   normalizedName: normalizedYampacaName
               )
           }),
           !isYampacaCalled {
            isYampacaCalled = true
            return true
        }

        guard isWalkTriggerEnabled else { return false }

        let walkKeywordCount = normalizedText
            .components(separatedBy: "산책")
            .count - 1
        currentRecognitionWalkKeywordCount = max(
            currentRecognitionWalkKeywordCount,
            walkKeywordCount
        )

        if committedWalkKeywordCount + currentRecognitionWalkKeywordCount >= 2,
           !isWalkRequested {
            isWalkRequested = true
            resetWalkKeywordSequence()
            return true
        }
        return false
    }

    private func commitCurrentWalkKeywords() {
        if currentRecognitionWalkKeywordCount > 0 {
            committedWalkKeywordCount = min(
                committedWalkKeywordCount + currentRecognitionWalkKeywordCount,
                1
            )
        } else {
            committedWalkKeywordCount = 0
        }
        currentRecognitionWalkKeywordCount = 0
    }

    private func resetWalkKeywordSequence() {
        committedWalkKeywordCount = 0
        currentRecognitionWalkKeywordCount = 0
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

    private func updateRecognitionCandidates(
        from result: SFSpeechRecognitionResult
    ) {
        var candidates: [String] = []
        var seen: Set<String> = []

        func append(_ candidate: String) {
            let trimmed = candidate.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            candidates.append(trimmed)
        }

        for transcription in result.transcriptions.prefix(5) {
            append(transcription.formattedString)
            for segment in transcription.segments {
                append(segment.substring)
                segment.alternativeSubstrings.prefix(4).forEach(append)
            }
        }
        latestRecognitionCandidates = candidates
    }

    private func isYampacaNameMatch(
        candidate: String,
        normalizedName: String
    ) -> Bool {
        let normalizedCandidate = normalizedSpeechText(candidate)
        guard !normalizedCandidate.isEmpty else { return false }
        if normalizedCandidate.contains(normalizedName) {
            return true
        }

        let nameCharacters = Array(normalizedName)
        let candidateCharacters = Array(normalizedCandidate)
        guard nameCharacters.count >= 2,
              candidateCharacters.count >= nameCharacters.count else {
            return false
        }

        let nameTokens = koreanPhoneticTokens(normalizedName)
        guard !nameTokens.isEmpty else { return false }

        let windowLength = nameCharacters.count
        for startIndex in 0...(candidateCharacters.count - windowLength) {
            let endIndex = startIndex + windowLength
            let window = String(candidateCharacters[startIndex..<endIndex])
            let candidateTokens = koreanPhoneticTokens(window)
            let distance = levenshteinDistance(nameTokens, candidateTokens)
            let longestCount = max(nameTokens.count, candidateTokens.count)
            guard longestCount > 0 else { continue }

            let distanceRatio = Double(distance) / Double(longestCount)
            let acceptedRatio = nameCharacters.count == 2 ? 0.34 : 0.28
            if distanceRatio <= acceptedRatio {
                return true
            }
        }
        return false
    }

    private func koreanPhoneticTokens(_ text: String) -> [Int] {
        text.unicodeScalars.flatMap { scalar -> [Int] in
            let value = Int(scalar.value)
            guard value >= 0xAC00, value <= 0xD7A3 else {
                return [1_000 + value]
            }

            let syllableIndex = value - 0xAC00
            let initial = syllableIndex / 588
            let vowel = (syllableIndex % 588) / 28
            let finalConsonant = syllableIndex % 28
            return [
                100 + initial,
                200 + vowel,
                300 + finalConsonant
            ]
        }
    }

    private func levenshteinDistance(
        _ lhs: [Int],
        _ rhs: [Int]
    ) -> Int {
        guard !lhs.isEmpty else { return rhs.count }
        guard !rhs.isEmpty else { return lhs.count }

        var previous = Array(0...rhs.count)
        for (lhsIndex, lhsToken) in lhs.enumerated() {
            var current = Array(repeating: 0, count: rhs.count + 1)
            current[0] = lhsIndex + 1

            for (rhsIndex, rhsToken) in rhs.enumerated() {
                let substitutionCost = lhsToken == rhsToken ? 0 : 1
                current[rhsIndex + 1] = min(
                    current[rhsIndex] + 1,
                    previous[rhsIndex + 1] + 1,
                    previous[rhsIndex] + substitutionCost
                )
            }
            previous = current
        }
        return previous[rhs.count]
    }

    private func normalizedSpeechText(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
        .filter { $0.isLetter || $0.isNumber }
    }

    private func makeCallFallWhimperBuffer(
        format: AVAudioFormat
    ) -> AVAudioPCMBuffer? {
        let duration = 2.35
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ), let samples = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = frameCount

        let cries: [(start: Double, end: Double, high: Double, low: Double)] = [
            (0.00, 0.58, 690, 390),
            (0.68, 1.30, 610, 335),
            (1.40, 2.32, 540, 270)
        ]
        var phase = 0.0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            var sample = 0.0

            if let cry = cries.first(where: {
                time >= $0.start && time <= $0.end
            }) {
                let progress = (time - cry.start) / (cry.end - cry.start)
                let envelope = sin(.pi * progress)
                let vibrato = sin(time * .pi * 18) * 18
                let frequency = cry.high
                    + ((cry.low - cry.high) * progress)
                    + vibrato
                phase += (2 * .pi * frequency) / format.sampleRate

                let plaintiveTone = sin(phase) * 0.42
                    + sin((phase * 2.03) + 0.4) * 0.10
                    + sin((phase * 0.51) - 0.2) * 0.06
                let tremble = 0.82 + (sin(time * .pi * 24) * 0.18)
                sample = plaintiveTone * envelope * tremble
            }
            samples[frame] = Float(max(-0.82, min(0.82, sample)))
        }
        return buffer
    }

    private func makeCallApproachBuffer(
        format: AVAudioFormat,
        doubleBark: Bool
    ) -> AVAudioPCMBuffer? {
        let duration = doubleBark ? 0.72 : 1.05
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ), let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            let envelope: Double
            let pitch: Double

            if doubleBark {
                let syllableStart = time < 0.31 ? 0.0 : 0.37
                let progress = (time - syllableStart) / 0.29
                if (0...1).contains(progress) {
                    envelope = pow(sin(.pi * progress), 0.7)
                    pitch = (time < 0.31 ? 435.0 : 485.0)
                        - (135 * progress)
                        + (sin(time * .pi * 26) * 14)
                } else {
                    envelope = 0
                    pitch = 350
                }
            } else {
                let progress = time / duration
                envelope = min(1, time / 0.09)
                    * min(1, (duration - time) / 0.22)
                pitch = 530 + (265 * min(1, progress * 2.8))
                    - (130 * max(0, progress - 0.34))
                    + (sin(time * .pi * 15) * 19)
            }

            phase += (2 * .pi * pitch) / format.sampleRate
            let voice = sin(phase) * 0.32
                + sin(phase * 2.02) * 0.13
                + sin(phase * 3.05) * 0.05
            let breath = sin(time * 17_303) * 0.018
            samples[frame] = Float((voice + breath) * envelope)
        }
        return buffer
    }

    private func makeSnackAnticipationBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 0.72
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount
        var phase = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            let beat = time < 0.32 ? time : time - 0.36
            let active = time < 0.28 || (time > 0.36 && time < 0.68)
            let envelope = active ? pow(max(0, sin(.pi * beat / 0.29)), 1.2) : 0
            let pitch = (time < 0.32 ? 330.0 : 405.0) + 55 * beat
            phase += 2 * .pi * pitch / format.sampleRate
            let breath = sin(phase) * 0.23 + sin(phase * 1.97) * 0.08
            samples[frame] = Float(breath * envelope)
        }
        return buffer
    }

    private func makeSnackLoveBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 1.35
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var phase = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            let syllable: (start: Double, length: Double, basePitch: Double)
            switch time {
            case ..<0.25:
                syllable = (0, 0.23, 405)
            case 0.34..<0.64:
                syllable = (0.34, 0.28, 465)
            default:
                syllable = (0.73, 0.60, 505)
            }
            let progress = (time - syllable.start) / syllable.length
            guard (0...1).contains(progress) else {
                samples[frame] = 0
                continue
            }
            let envelope = pow(sin(.pi * progress), 0.8)
            let pitch = syllable.basePitch
                + 95 * sin(.pi * progress)
                + (time > 0.73 ? 55 * progress : 0)
                + 9 * sin(time * .pi * 16)
            phase += 2 * .pi * pitch / format.sampleRate
            let voice = sin(phase) * 0.28
                + sin(phase * 2.01) * 0.10
                + sin(phase * 3.02) * 0.035
            let breath = sin(time * 13_971) * 0.009
            samples[frame] = Float((voice + breath) * envelope)
        }
        return buffer
    }

    private func makeTrainingClapBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 1.20
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        let contacts = [0.33, 0.63, 0.93]
        var seed: UInt32 = 0xC1A9_2026
        var previousNoise = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            seed = 1_664_525 &* seed &+ 1_013_904_223
            let noise = Double(seed) / Double(UInt32.max) * 2 - 1
            let crispNoise = noise - previousNoise * 0.55
            previousNoise = noise

            var sample = 0.0
            for contact in contacts {
                let age = time - contact
                guard age >= 0, age < 0.13 else { continue }
                let envelope = min(1, age / 0.003) * exp(-age * 39)
                let pawTone = sin(2 * .pi * 185 * age) * exp(-age * 28)
                sample += (crispNoise * 0.24 + pawTone * 0.075) * envelope
            }
            samples[frame] = Float(sample)
        }
        return buffer
    }

    private func makeHandRequestBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 0.48
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount
        var phase = 0.0
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            let progress = time / duration
            let envelope = pow(max(0, sin(.pi * progress)), 1.4)
            let questioningPitch = 320 + (100 * progress)
                + (sin(time * .pi * 13) * 11)
            phase += 2 * .pi * questioningPitch / format.sampleRate
            samples[frame] = Float(
                (sin(phase) * 0.24 + sin(phase * 2.03) * 0.06) * envelope
            )
        }
        return buffer
    }

    private func makeHandSniffBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let duration = 0.90
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ), let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        let sniffs: [(Double, Double)] = [
            (0.00, 0.22), (0.30, 0.53), (0.62, 0.87)
        ]
        var phase = 0.0
        var noiseState: UInt32 = 0x51A7_1F03
        var filteredNoise = 0.0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / format.sampleRate
            guard let sniff = sniffs.first(where: { time >= $0.0 && time <= $0.1 }) else {
                samples[frame] = 0
                continue
            }
            let progress = (time - sniff.0) / (sniff.1 - sniff.0)
            let envelope = pow(max(0, sin(.pi * progress)), 1.4)
            noiseState = noiseState &* 1_664_525 &+ 1_013_904_223
            let whiteNoise = Double(noiseState & 0xFFFF) / 32_767.5 - 1
            filteredNoise = filteredNoise * 0.72 + whiteNoise * 0.28
            phase += (2 * .pi * (220 + 48 * progress)) / format.sampleRate
            let nasalTone = sin(phase) * 0.08 + sin(phase * 2.02) * 0.025
            samples[frame] = Float((filteredNoise * 0.26 + nasalTone) * envelope)
        }
        return buffer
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
