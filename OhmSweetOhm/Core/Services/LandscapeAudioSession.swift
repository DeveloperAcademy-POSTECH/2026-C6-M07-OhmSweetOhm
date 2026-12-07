// LandscapeAudioSession.swift
// 마이크 입력과 캐릭터 소리 재생에 사용할 공통 오디오 세션을 설정합니다.
// 카메라·음성 인식·재생기가 서로 다른 세션 설정을 덮어쓰지 않도록 같은 준비 함수를 사용합니다.
// 스피커 출력 복구는 실제 출력 경로가 바뀌었을 때 호출합니다.

import AVFoundation

/// Shared by landscape speech recognition and pet playback so neither restores
/// a quiet receiver route when it reactivates the recording session.
@MainActor
enum LandscapeAudioSession {
    static var isPlayingCelebration = false
    static var usesVoiceProcessing = false // Enabled only while attached speech owns capture.

    static var hasExternalOutput: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            $0.portType != .builtInReceiver && $0.portType != .builtInSpeaker
        }
    }

    static func prepare() throws {
        let session = AVAudioSession.sharedInstance()
        // The inaudible Ring/Silent probe must work while microphone capture is active.
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        DeviceSoundPolicy.shared.start()
        if isPlayingCelebration {
            // Long songs use media playback, without the microphone's voice-chat ducking.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            return
        }
        // Keep media speakers available while the phone microphone is recording.
        // Do not carry a previous voice-chat session's HFP option into media output.
        let required: AVAudioSession.CategoryOptions = [
            .defaultToSpeaker, .mixWithOthers, .allowBluetoothA2DP, .allowAirPlay
        ]
        let mode: AVAudioSession.Mode = usesVoiceProcessing && !hasExternalOutput ? .voiceChat : .default
        if session.category != .playAndRecord || session.mode != mode
            || !session.categoryOptions.isSuperset(of: required) {
            try session.setCategory(.playAndRecord, mode: mode, options: required)
        }
        try session.setActive(true)
        if let microphone = session.availableInputs?.first(where: { $0.portType == .builtInMic }),
           session.preferredInput?.uid != microphone.uid {
            try session.setPreferredInput(microphone)
        }
        try protectSpeakerOutput()
    }

    static func protectSpeakerOutput() throws {
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playAndRecord else { return }
        let outputs = session.currentRoute.outputs
        // Never replace an external speaker, headphones, Bluetooth, or AirPlay.
        guard !outputs.isEmpty,
              outputs.allSatisfy({ $0.portType == .builtInReceiver || $0.portType == .builtInSpeaker }),
              outputs.contains(where: { $0.portType == .builtInReceiver }) else { return }
        try session.overrideOutputAudioPort(.speaker)
    }
}
