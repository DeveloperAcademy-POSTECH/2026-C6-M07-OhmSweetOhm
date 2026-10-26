import AVFoundation
import Combine

/// Original per-emotion vocal cues synchronized with the closed-lid pose swap.
@MainActor
final class OSOEmotionSoundPlayer: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var nextTake: [OSOEmotion: Int] = [:]
    private var completionTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var onActivityChanged: (@MainActor (Bool) -> Void)?

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
    }

    func play(_ emotion: OSOEmotion, eating: Bool = false, onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        stop()
        let take = nextTake[emotion, default: 0]
        guard let cue = OSOEmotionVoiceCue(emotion, variant: take, eating: eating) else { return }
        do {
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
            }
            self.onActivityChanged = onActivityChanged
            onActivityChanged(true)
            try OSOLandscapeAudioSession.prepare()
            player.volume = cue.volume
            engine.mainMixerNode.outputVolume = 1
            engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)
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
            let duration = Double(buffer.frameLength) / buffer.format.sampleRate
            completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(duration + 0.7)) } catch { return }
                guard let self, self.generation == token else { return }
                self.stop()
            }
            player.play()
            nextTake[emotion] = (take + 1) % OSOEmotionVoiceCue.variantCount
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
