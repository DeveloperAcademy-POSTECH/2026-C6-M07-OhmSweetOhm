import AVFoundation
import Combine

/// Original per-emotion vocal cues synchronized with the closed-lid pose swap.
@MainActor
final class OSOEmotionSoundPlayer: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var policy = OSOVocalizationPolicy()
    private struct Calibration: Codable {
        let correctionDB: Double
        let systemVolume: Float
        let route: String
        let verified: Bool
    }
    private let calibrationKey = "yampaca.audio.50cm.calibration.v2"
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

    private func resource(_ emotion: OSOEmotion, variant: Int) -> String {
        OSOEmotionVoiceCue(emotion, variant: variant)?.resource ?? ""
    }

    private func correction(for resource: String) -> Double {
        guard let value = calibrations[resource], value.route == route,
              abs(value.systemVolume - systemVolume) < 0.001 else { return 0 }
        return value.correctionDB
    }

    func calibrationStatus(_ emotion: OSOEmotion, variant: Int) -> String {
        guard let value = calibrations[resource(emotion, variant: variant)], value.route == route,
              abs(value.systemVolume - systemVolume) < 0.001 else { return "실측 보정 전 · 기기 볼륨/출력이 바뀌면 다시 측정하세요." }
        return String(format: "%+.1fdB 보정 · %@", value.correctionDB,
                      value.verified ? "50cm에서 60~65dBA 실측 확인" : "보정 적용됨 · 다시 재생해 측정 필요")
    }

    func preview(_ emotion: OSOEmotion, variant: Int,
                 onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        guard let cue = OSOEmotionVoiceCue(emotion, variant: variant) else { return }
        lastPreview = nil
        play(cue, emotion: emotion, onActivityChanged: onActivityChanged)
        if engine.isRunning {
            lastPreview = (cue.resource, correction(for: cue.resource), systemVolume, route, false)
        }
    }

    func calibrate(_ emotion: OSOEmotion, variant: Int, measuredDBA: Double) -> String {
        let key = resource(emotion, variant: variant)
        guard measuredDBA.isFinite, (20...110).contains(measuredDBA),
              let preview = lastPreview, preview.completed, preview.resource == key,
              preview.route == route, abs(preview.volume - systemVolume) < 0.001,
              preview.correction == correction(for: key) else {
            return "선택한 소리를 현재 기기 볼륨으로 먼저 재생하고 실측값을 입력하세요."
        }
        let verified = (60...65).contains(measuredDBA)
        calibrations[key] = Calibration(
            correctionDB: verified ? preview.correction : OSOVoiceLevel.correctedDB(current: preview.correction, measuredDBA: measuredDBA),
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
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
    }

    func play(_ emotion: OSOEmotion, speechIsActive: Bool = false,
              onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        stop()
        let now = ProcessInfo.processInfo.systemUptime
        guard let cue = policy.cue(for: emotion, at: now, speechIsActive: speechIsActive) else { return }
        play(cue, emotion: emotion, onActivityChanged: onActivityChanged)
    }

    private func play(_ cue: OSOEmotionVoiceCue, emotion: OSOEmotion,
                      onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        stop()
        lastPreview = nil
        let now = ProcessInfo.processInfo.systemUptime
        do {
            let session = AVAudioSession.sharedInstance()
            if session.category != .playAndRecord || !session.categoryOptions.contains(.defaultToSpeaker) {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            }
            try session.setActive(true)
            // Only repair an unintended receiver route; preserve selected external outputs.
            if session.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver }) {
                try session.overrideOutputAudioPort(.speaker)
            }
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
                var peak: Float = 0
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<count { peak = max(peak, abs(channels[channel][frame])) }
                }
                let playbackGain = OSOEmotionVoiceCue.playbackGain(peak: peak)
                for channel in 0..<Int(buffer.format.channelCount) {
                    for frame in 0..<count { channels[channel][frame] *= playbackGain }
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
                let gain = OSOVoiceLevel.gain(rms: rms, peak: peak, correctionDB: adjustment)
                let requested = rms > 0 ? OSOVoiceLevel.referenceRMS / rms * pow(10, adjustment / 20) : 0
                levelStatus = gain + 0.0001 < requested
                    ? "피크 제한 적용 · 목표 음압 도달 여부를 실측으로 확인하세요."
                    : "기본 음량 정규화 적용 · 실제 dBA는 외부 측정이 필요해요."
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
            engine.mainMixerNode.outputVolume = 1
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
