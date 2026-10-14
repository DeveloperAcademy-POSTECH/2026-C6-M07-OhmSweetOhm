import AVFoundation

@MainActor
final class OSOHomeHurtSoundPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(
        standardFormatWithSampleRate: 44_100,
        channels: 1
    )!

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func play() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            guard let buffer = makeHurtWhimper() else { return }
            player.stop()
            player.scheduleBuffer(buffer, at: nil)
            player.play()
        } catch {
#if DEBUG
            print("홈 양파카 움찔 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    func stop() {
        player.stop()
        engine.stop()
    }

    private func makeHurtWhimper() -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let count = AVAudioFrameCount(sampleRate * 0.74)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = count

        var voicePhase = 0.0
        for frame in 0..<Int(count) {
            let time = Double(frame) / sampleRate
            let first = time < 0.21
            let second = time >= 0.27 && time < 0.74
            let progress = first ? time / 0.21 : (time - 0.27) / 0.47
            let envelope = (first || second)
                ? pow(max(0, sin(.pi * progress)), first ? 0.65 : 1.1)
                : 0
            let frequency = first
                ? 680 - 200 * progress
                : 500 - 185 * max(0, progress)
                    + 11 * sin(time * 52)
            voicePhase += 2 * .pi * frequency / sampleRate
            let voice = sin(voicePhase) + 0.28 * sin(voicePhase * 2.01)
            let airy = sin(time * 11_137) * sin(time * 7_301) * 0.08
            samples[frame] = Float(envelope * (voice * 0.24 + airy))
        }
        return buffer
    }
}
