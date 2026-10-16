import AVFoundation
import Combine

/// Attached-mode voice, made from the existing Yampaca recordings.
@MainActor
final class OSOEmotionSoundPlayer: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let voice = AVAudioUnitTimePitch()
    private var completionTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var onActivityChanged: (@MainActor (Bool) -> Void)?

    init() {
        engine.attach(player)
        engine.attach(voice)
        engine.connect(player, to: voice, format: nil)
        engine.connect(voice, to: engine.mainMixerNode, format: nil)
    }

    func play(_ emotion: OSOEmotion, onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        stop()
        let cue = Cue(emotion)
        do {
            guard let url = Bundle.main.url(forResource: cue.resource, withExtension: "wav") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let file = try AVAudioFile(forReading: url)
            let frames = min(file.length, AVAudioFramePosition(file.processingFormat.sampleRate * cue.duration))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
            try file.read(into: buffer, frameCount: AVAudioFrameCount(frames))
            // Fade both ends of clipped recordings to avoid audible clicks.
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
            }
            self.onActivityChanged = onActivityChanged
            onActivityChanged(true)
            let session = AVAudioSession.sharedInstance()
            // Share the microphone session; switching to ambient would stop listening.
            if session.category != .playAndRecord {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            }
            try session.setActive(true)
            voice.pitch = cue.pitch
            voice.rate = cue.rate
            player.volume = cue.volume
            engine.connect(player, to: voice, format: file.processingFormat)
            engine.connect(voice, to: engine.mainMixerNode, format: file.processingFormat)
            engine.prepare()
            try engine.start()
            let token = generation
            player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == token else { return }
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
            let duration = Double(buffer.frameLength) / buffer.format.sampleRate / Double(cue.rate)
            completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(duration + 0.7)) } catch { return }
                guard let self, self.generation == token else { return }
                self.stop()
            }
            player.play()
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

    private struct Cue {
        let resource: String
        let pitch: Float
        let rate: Float
        let volume: Float
        let duration: Double

        init(_ emotion: OSOEmotion) {
            switch emotion {
            case .idle:
                (resource, pitch, rate, volume, duration) = ("YampacaSearching", -180, 0.9, 0.28, 0.7)
            case .greeting:
                (resource, pitch, rate, volume, duration) = ("YampacaGreeting", 0, 1, 0.65, 1.04)
            case .happy:
                (resource, pitch, rate, volume, duration) = ("YampacaPettingHappy", 120, 1.08, 0.65, 1.8)
            case .surprised:
                (resource, pitch, rate, volume, duration) = ("YampacaDiscovery", 240, 1.2, 0.68, 1.0)
            case .questioned:
                (resource, pitch, rate, volume, duration) = ("YampacaSearching", 160, 1.05, 0.55, 1.25)
            case .disappointed:
                (resource, pitch, rate, volume, duration) = ("YampacaGreeting", -350, 0.75, 0.5, 1.04)
            case .angry:
                (resource, pitch, rate, volume, duration) = ("YampacaDiscovery", -450, 1.18, 0.7, 0.95)
            }
        }
    }
}
