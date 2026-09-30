import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class PetCamViewModel: ObservableObject {
    @Published private(set) var isListening = false
    @Published private(set) var displayedText = ""
    @Published private(set) var isWalkModeActive = false
    @Published private(set) var isWalkEndConfirmationPresented = false
    @Published private(set) var walkResult: OSOWalkResult?
    @Published private(set) var isWalkConfirmationPresented = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let audioEngine = AVAudioEngine()
    private let inventoryStore: OSOMaterialInventoryStore
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var walkStartedAt: Date?
    private var hasInputTap = false
    private var wantsToListen = false
    private var isPushToTalkPressed = false
    private var isRequestingPermission = false

    convenience init() {
        self.init(inventoryStore: .shared)
    }

    init(inventoryStore: OSOMaterialInventoryStore) {
        self.inventoryStore = inventoryStore
    }

    func beginPushToTalk() {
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
            finishRecognition()
        }
        processRecognizedText()
    }

    func startWalkMode() {
        isWalkConfirmationPresented = false
        isWalkEndConfirmationPresented = false
        walkResult = nil
        displayedText = ""
        walkStartedAt = Date()
        isWalkModeActive = true
    }

    func presentWalkEndConfirmation() {
        guard isWalkModeActive else { return }
        isWalkEndConfirmationPresented = true
    }

    func finishWalk() {
        guard isWalkModeActive else { return }

        let duration = Date().timeIntervalSince(walkStartedAt ?? Date())
        let collectedMaterials = makePlaceholderWalkCollection()
        inventoryStore.add(collectedMaterials)

        walkResult = OSOWalkResult(
            duration: duration,
            materials: collectedMaterials
        )
        isWalkEndConfirmationPresented = false
        isWalkModeActive = false
        walkStartedAt = nil
        displayedText = ""
    }

    func dismissWalkResult() {
        walkResult = nil
    }

    func dismissWalkEndConfirmation() {
        isWalkEndConfirmationPresented = false
    }

    func dismissWalkConfirmation() {
        isWalkConfirmationPresented = false
    }

    func stop() {
        isPushToTalkPressed = false
        wantsToListen = false
        isWalkEndConfirmationPresented = false
        walkStartedAt = nil
        tearDownRecognition()
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    private func startRecognition() {
        guard wantsToListen, recognizer?.isAvailable == true else {
            displayedText = "지금은 음성 인식을 사용할 수 없어요"
            wantsToListen = false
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
            request.contextualStrings = ["산책", "산책 가자", "같이 걷자"]
            recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0 else {
                displayedText = "마이크를 시작할 수 없어요"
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
                            self.finishRecognition()
                            return
                        }
                    }

                    if error != nil || result?.isFinal == true {
                        self.finishRecognition()
                    }
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
        } catch {
            tearDownRecognition()
            displayedText = "음성 인식을 시작하지 못했어요"
            wantsToListen = false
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
        let normalizedText = displayedText.filter {
            !$0.isWhitespace && !$0.isPunctuation
        }
        let walkKeywordCount = normalizedText
            .components(separatedBy: "산책")
            .count - 1

        if walkKeywordCount >= 2,
           !isWalkModeActive,
           !isWalkConfirmationPresented {
            isWalkConfirmationPresented = true
            return true
        }
        return false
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

    private func makePlaceholderWalkCollection() -> [OSOCollectedMaterial] {
        let materialCount = Int.random(in: 1...OSOWalkMaterial.allCases.count)
        let selectedMaterials = Set(
            OSOWalkMaterial.allCases.shuffled().prefix(materialCount)
        )

        return OSOWalkMaterial.allCases.compactMap { material in
            guard selectedMaterials.contains(material) else { return nil }
            return OSOCollectedMaterial(
                material: material,
                amount: Int.random(in: material.placeholderAmountRange)
            )
        }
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
