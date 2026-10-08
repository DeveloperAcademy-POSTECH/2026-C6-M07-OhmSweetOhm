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
    private let reactionAudioEngine = AVAudioEngine()
    private let callFallAudioNode = AVAudioPlayerNode()
    private let snackAnticipationAudioNode = AVAudioPlayerNode()
    private var isCallFallAudioConfigured = false
    private var isSnackAnticipationAudioConfigured = false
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

    func beginPushToTalk() {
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

    func setWalkTriggerEnabled(_ isEnabled: Bool) {
        isWalkTriggerEnabled = isEnabled
        if !isEnabled {
            isWalkRequested = false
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
        isYampacaCallTriggerEnabled = true
    }

    func stop() {
        recognitionGeneration &+= 1
        analysisTimeoutTask?.cancel()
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
        callFallAudioNode.stop()
        snackAnticipationAudioNode.stop()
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
            request.contextualStrings = Array(Set([
                activeYampacaName,
                "\(activeYampacaName)아",
                "\(activeYampacaName)야",
                "\(activeYampacaName) 이리 와",
                "\(activeYampacaName) 여기 와",
                "산책",
                "산책 가자",
                "같이 걷자"
            ]))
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

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            microphoneState = .listening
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
        audioEngine.reset()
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
