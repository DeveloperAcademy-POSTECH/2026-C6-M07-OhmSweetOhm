// EmotionSoundPlayer.swift
// 감정 소리와 경청 확인음을 재생하고 기기별 음량 보정을 저장합니다.
// 말을 듣거나 다른 소리를 재생하는 상태에 맞춰 중복 재생을 제어합니다.
// PCM 이득은 디지털 증폭값입니다. 실제 dBA는 기기 볼륨·출력 장치에 따라 달라 별도 측정이 필요합니다.

import AVFoundation
import Combine

/// Original per-emotion vocal cues synchronized with the closed-lid pose swap.
@MainActor
final class EmotionSoundPlayer: ObservableObject {
    private var muteSubscription: AnyCancellable?
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    var isPlaying: Bool { player.isPlaying }
    private var policy = VocalizationPolicy()
    private struct Calibration: Codable {
        let correctionDB: Double
        let systemVolume: Float
        let route: String
        let verified: Bool
    }
    private let calibrationKey = "yampaca.audio.50cm.calibration.v5"
    private var calibrations: [String: Calibration] = [:]
    private var lastPreview: (resource: String, correction: Double, volume: Float, route: String, completed: Bool)?
    @Published private(set) var levelStatus = "50cm · 60~65dBA 목표 · 실측 보정 전"
    @Published private(set) var calibrationRevision = 0
    @Published private(set) var playbackLevels = "아직 재생한 소리가 없어요."
    var systemVolume: Float { AVAudioSession.sharedInstance().outputVolume }
    var outputRouteDescription: String {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return outputs.isEmpty ? "출력 장치 확인 전" : outputs.map { "\($0.portName) (\($0.portType.rawValue))" }.joined(separator: ", ")
    }
    private var route: String {
        AVAudioSession.sharedInstance().currentRoute.outputs.map { $0.uid }.joined(separator: "|")
    }

    private func resource(_ emotion: Emotion, variant: Int) -> String {
        EmotionVoiceCue(emotion, variant: variant)?.resource ?? ""
    }

    private func correction(for resource: String) -> Double {
        guard let value = calibrations[resource], value.route == route,
              abs(value.systemVolume - systemVolume) < 0.001 else { return 0 }
        return value.correctionDB
    }

    func calibrationStatus(_ emotion: Emotion, variant: Int) -> String {
        guard let value = calibrations[resource(emotion, variant: variant)], value.route == route,
              abs(value.systemVolume - systemVolume) < 0.001 else { return "실측 보정 전 · 기기 볼륨/출력이 바뀌면 다시 측정하세요." }
        return String(format: "%+.1fdB 보정 · %@", value.correctionDB,
                      value.verified ? "50cm에서 60~65dBA 실측 확인" : "보정 적용됨 · 다시 재생해 측정 필요")
    }

    func preview(_ emotion: Emotion, variant: Int,
                 onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        guard let cue = EmotionVoiceCue(emotion, variant: variant) else { return }
        lastPreview = nil
        play(cue, emotion: emotion, onActivityChanged: onActivityChanged)
        if engine.isRunning {
            lastPreview = (cue.resource, correction(for: cue.resource), systemVolume, route, false)
        }
    }

    func calibrate(_ emotion: Emotion, variant: Int, measuredDBA: Double) -> String {
        let key = resource(emotion, variant: variant)
        guard measuredDBA.isFinite, (20...110).contains(measuredDBA),
              let preview = lastPreview, preview.completed, preview.resource == key,
              preview.route == route, abs(preview.volume - systemVolume) < 0.001,
              preview.correction == correction(for: key) else {
            return "선택한 소리를 현재 기기 볼륨으로 먼저 재생하고 실측값을 입력하세요."
        }
        let verified = (60...65).contains(measuredDBA)
        calibrations[key] = Calibration(
            correctionDB: verified ? preview.correction : VoiceLevel.correctedDB(current: preview.correction, measuredDBA: measuredDBA),
            systemVolume: systemVolume, route: route, verified: verified)
        if let data = try? JSONEncoder().encode(calibrations) { UserDefaults.standard.set(data, forKey: calibrationKey) }
        lastPreview = nil
        calibrationRevision += 1
        return verified ? "현재 소리가 목표 범위에 들어와요. 이 설정을 저장했어요." : "보정했어요. 같은 소리를 다시 재생해서 측정하세요."
    }
    private var completionTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var onActivityChanged: (@MainActor (Bool) -> Void)?

    init() {
        if let data = UserDefaults.standard.data(forKey: calibrationKey),
           let saved = try? JSONDecoder().decode([String: Calibration].self, from: data) { calibrations = saved }
        muteSubscription = DeviceSoundPolicy.shared.$isMuted.sink { [weak self] muted in
            self?.engine.mainMixerNode.outputVolume = muted ? 0 : 1
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
    }

    func play(_ emotion: Emotion, speechIsActive: Bool = false, synchronized: Bool = false,
              onPlaybackStarted: @escaping @MainActor () -> Void = {},
              onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        // A rejected duplicate or neutral return must not cut off the current voice.
        let now = ProcessInfo.processInfo.systemUptime
        guard let cue = policy.cue(for: emotion, at: now, speechIsActive: speechIsActive, synchronized: synchronized) else { return }
        play(cue, emotion: emotion, onPlaybackStarted: onPlaybackStarted, onActivityChanged: onActivityChanged)
    }

    private func play(_ cue: EmotionVoiceCue, emotion: Emotion,
                      onPlaybackStarted: @escaping @MainActor () -> Void = {},
                      onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        stop()
        lastPreview = nil
        let now = ProcessInfo.processInfo.systemUptime
        do {
            try LandscapeAudioSession.prepare()
            guard let url = Bundle.main.url(forResource: cue.resource, withExtension: "wav") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let file = try AVAudioFile(forReading: url)
            let frames = file.length
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
            try file.read(into: buffer, frameCount: AVAudioFrameCount(frames))
            // Gentle edge fades also protect future replacement recordings.
            if let channels = buffer.floatChannelData {
                let count = Int(buffer.frameLength)
                let fade = min(count / 2, Int(file.processingFormat.sampleRate * 0.025))
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<fade {
                        let gain = Float(frame) / Float(max(1, fade))
                        channels[channel][frame] *= gain
                        channels[channel][count - 1 - frame] *= gain
                    }
                }
                var energy = 0.0
                var peak = 0.0
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<count {
                        let sample = Double(channels[channel][frame])
                        energy += sample * sample
                        peak = max(peak, abs(sample))
                    }
                }
                let rms = sqrt(energy / Double(max(1, count * Int(buffer.format.channelCount))))
                let adjustment = correction(for: cue.resource)
                // Apply requested gain without an app-level peak ceiling.
                let gain = VoiceLevel.gain(rms: rms, peak: peak, correctionDB: adjustment)
                levelStatus = "기존 설정에 +20dB 추가 · 앱 피크 제한 해제 · 출력 왜곡 가능"
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<count { channels[channel][frame] *= Float(gain) }
                }
                playbackLevels = String(format: "디지털 출력 RMS %.1fdBFS · 피크 %.1fdBFS · 보정 %+.1fdB",
                    20 * log10(max(rms * gain, 0.000001)),
                    20 * log10(max(peak * gain, 0.000001)), adjustment)
            }
            self.onActivityChanged = onActivityChanged
            onActivityChanged(true)
            player.volume = 1
            engine.mainMixerNode.outputVolume = DeviceSoundPolicy.shared.volume
            engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
            engine.prepare()
            try engine.start()
            let token = generation
            player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == token else { return }
                    if self.lastPreview?.resource == cue.resource { self.lastPreview?.completed = true }
                    // Let the speaker's acoustic tail finish before listening again.
                    self.completionTask?.cancel()
                    self.completionTask = Task { [weak self] in
                        do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                        guard let self, self.generation == token else { return }
                        self.stop()
                    }
                }
            }
            // Also resume listening if an audio interruption prevents completion.
            let duration = Double(buffer.frameLength) / buffer.format.sampleRate
            completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(duration + 0.7)) } catch { return }
                guard let self, self.generation == token else { return }
                self.stop()
            }
            player.play()
            if player.isPlaying { onPlaybackStarted() }
            policy.didPlay(emotion, at: now)
        } catch {
            stop()
#if DEBUG
            print("감정 울음소리 재생 실패: \(error)")
#endif
        }
    }

    func stop() {
        generation &+= 1
        completionTask?.cancel()
        completionTask = nil
        player.stop()
        engine.stop()
        let callback = onActivityChanged
        onActivityChanged = nil
        callback?(false)
    }

}

/// Short non-speech feedback uses a separate player: it never tears down ASR,
/// replaces an emotional vocalization, or emits a hardware command.
@MainActor
final class ListeningSoundPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    private struct Calibration: Codable {
        let correctionDB: Double
        let systemVolume: Float
        let route: String
        let verified: Bool
    }
    // A changed waveform requires a fresh acoustic measurement.
    private let calibrationKey = "yampaca.audio.listening.50cm.v6"
    private var calibration: Calibration?
    private var muteSubscription: AnyCancellable?
    private var player: AVAudioPlayer?
    private var onActivityChanged: (@MainActor (Bool) -> Void)?
    private var completionTask: Task<Void, Never>?
    var isPlaying: Bool { player?.isPlaying == true }
    private var preview: (correction: Double, volume: Float, route: String, completed: Bool)?
    @Published private(set) var status = "50cm · 50~60dBA 목표 · 실측 보정 전"
    @Published private(set) var revision = 0
    var systemVolume: Float { AVAudioSession.sharedInstance().outputVolume }
    var outputRouteDescription: String {
        AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName).joined(separator: ", ")
    }
    private var route: String {
        AVAudioSession.sharedInstance().currentRoute.outputs.map(\.uid).joined(separator: "|")
    }
    private var correction: Double {
        guard let calibration, calibration.route == route,
              abs(calibration.systemVolume - systemVolume) < 0.001 else { return 0 }
        return calibration.correctionDB
    }
    var calibrationStatus: String {
        guard let calibration, calibration.route == route,
              abs(calibration.systemVolume - systemVolume) < 0.001 else {
            return "실측 보정 전 · 볼륨/출력이 바뀌면 다시 측정하세요."
        }
        return String(format: "%+.1fdB 보정 · %@", calibration.correctionDB,
                      calibration.verified ? "50cm · 50~60dBA 확인" : "재생 후 다시 측정 필요")
    }

    override init() {
        super.init()
        muteSubscription = DeviceSoundPolicy.shared.$isMuted.sink { [weak self] muted in
            self?.player?.volume = muted ? 0 : 1
        }
        if let data = UserDefaults.standard.data(forKey: calibrationKey) {
            calibration = try? JSONDecoder().decode(Calibration.self, from: data)
        }
    }

    func play(isPreview: Bool = false, onActivityChanged: @escaping @MainActor (Bool) -> Void = { _ in }) {
        stop()
        do {
            try LandscapeAudioSession.prepare()
            let applied = correction
            guard let url = Bundle.main.url(forResource: ListeningVoiceCue.resource, withExtension: "wav") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let file = try AVAudioFile(forReading: url)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length)) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try file.read(into: buffer)
            guard let channel = buffer.floatChannelData?[0] else { throw CocoaError(.fileReadCorruptFile) }
            let source = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            let samples = ListeningVoiceCue.acknowledgementSamples(source, correctionDB: applied)
            let audio = try AVAudioPlayer(data: AudioPCM.waveData(samples: samples,
                sampleRate: buffer.format.sampleRate, channels: 1))
            audio.delegate = self
            audio.volume = DeviceSoundPolicy.shared.volume
            audio.prepareToPlay()
            self.onActivityChanged = onActivityChanged
            onActivityChanged(true)
            guard audio.play() else { throw CocoaError(.fileReadUnknown) }
            player = audio
            completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(audio.duration + 0.8)) } catch { return }
                guard let self, self.player === audio else { return }
                self.stop()
            }
            LatencyAudit.record(isPreview ? "listening_sound_preview_start" : "listening_sound_playback_start")
            LatencyAudit.record("listening_sound_system_volume_\(Int(systemVolume * 100))")
            if isPreview { preview = (applied, systemVolume, route, false) }
            status = "경청 확인음 · 음꾸…"
        } catch {
            stop()
            status = "경청 확인음을 재생할 수 없어요."
        }
    }

    func calibrate(measuredDBA: Double) -> String {
        guard measuredDBA.isFinite, (20...110).contains(measuredDBA),
              let preview, preview.completed, preview.route == route,
              abs(preview.volume - systemVolume) < 0.001, preview.correction == correction else {
            return "현재 볼륨으로 확인음을 먼저 재생하고 실측값을 입력하세요."
        }
        let verified = ListeningVoiceCue.targetRange.contains(measuredDBA)
        calibration = Calibration(correctionDB: verified ? preview.correction
            : ListeningVoiceCue.correctedDB(current: preview.correction, measuredDBA: measuredDBA),
            systemVolume: systemVolume, route: route, verified: verified)
        if let data = try? JSONEncoder().encode(calibration) {
            UserDefaults.standard.set(data, forKey: calibrationKey)
        }
        self.preview = nil
        revision += 1
        return verified ? "50~60dBA 범위를 확인하고 저장했어요."
            : "55dBA 목표로 보정했어요. 다시 재생해서 측정하세요."
    }

    func stop() {
        completionTask?.cancel()
        completionTask = nil
        player?.stop()
        player = nil
        preview = nil
        let callback = onActivityChanged
        onActivityChanged = nil
        callback?(false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.player === player else { return }
            self.preview?.completed = flag
            self.player = nil
            self.completionTask?.cancel()
            self.completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                guard let self else { return }
                let callback = self.onActivityChanged
                self.onActivityChanged = nil
                callback?(false)
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor [weak self] in
            guard let self, self.player === player else { return }
            self.stop()
            self.status = "경청 확인음 재생이 중단됐어요. 다시 재생 후 측정하세요."
        }
    }
}
