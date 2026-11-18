import AVFoundation
import Foundation

@main
struct EmotionVoiceChecks {
    static func rms(_ samples: [Float]) -> Double {
        sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(1, samples.count)))
    }

    static func main() throws {
        precondition(VoiceLevel.normalizedSamples([]).isEmpty)
        precondition(VoiceLevel.normalizedSamples([.nan]).isEmpty)
        precondition(VoiceLevel.normalizedSamples([0, 0]) == [0, 0])
        precondition(VoiceLevel.gain(rms: 0.1, peak: 0.5, correctionDB: .nan) == 0)
        precondition(VoiceLevel.correctedDB(current: 0, measuredDBA: 72.5) == -10)
        // Quiet and loud copies must converge to the same output, without clipping.
        let source: [Float] = (0..<4410).map { Float(sin(Double($0) * 0.1)) }
        let quiet = VoiceLevel.normalizedSamples(source.map { $0 * 0.001 })
        let loud = VoiceLevel.normalizedSamples(source.map { $0 * 4 })
        precondition(zip(quiet, loud).allSatisfy { abs($0 - $1) < 0.00001 })
        precondition(abs(rms(quiet) - VoiceLevel.referenceRMS) < 0.00001)
        let transient = VoiceLevel.normalizedSamples([1] + Array(repeating: Float(0), count: 999))
        precondition(transient.map(abs).max()! <= Float(VoiceLevel.peakCeiling) + 0.00001)
        let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("OhmSweetOhm/Resources/Audio")
        var resources = ["YampacaSnackEating", "YampacaIdle_paka", "YampacaIdle_yangpa", ListeningVoiceCue.resource]
        for emotion in Emotion.allCases {
            for variant in 0..<EmotionVoiceCue.variantCount {
                if let cue = EmotionVoiceCue(emotion, variant: variant) { resources.append(cue.resource) }
                else { precondition(emotion == .idle) }
            }
        }
        for resource in resources {
            let file = try AVAudioFile(forReading: directory.appendingPathComponent(resource + ".wav"))
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            var samples = [Float]()
            for frame in 0..<Int(buffer.frameLength) {
                for channel in 0..<Int(buffer.format.channelCount) { samples.append(buffer.floatChannelData![channel][frame]) }
            }
            let normalized = VoiceLevel.normalizedSamples(samples)
            precondition(normalized.count == samples.count && normalized.allSatisfy(\.isFinite))
            let peak = normalized.map(abs).max()!
            precondition(peak <= Float(VoiceLevel.peakCeiling) + 0.00001)
            let expectedRMS = min(VoiceLevel.referenceRMS, rms(samples) * VoiceLevel.peakCeiling / Double(samples.map(abs).max()!))
            precondition(abs(rms(normalized) - expectedRMS) < 0.00001)
            if resource == ListeningVoiceCue.resource {
                precondition(ListeningVoiceCue.acknowledgementSamples(samples, correctionDB: 0) == normalized)
            }
            // Verify the idle player's WAV path preserves normalization and duration.
            let url = URL(fileURLWithPath: "/tmp/oso-normalized-voice.wav")
            try AudioPCM.waveData(samples: normalized, sampleRate: buffer.format.sampleRate,
                                  channels: Int(buffer.format.channelCount)).write(to: url)
            let decoded = try AVAudioFile(forReading: url)
            precondition(decoded.length == file.length && decoded.processingFormat.channelCount == buffer.format.channelCount)
            print(String(format: "%@: source RMS %.3f → %.3f, peak %.3f", resource, rms(samples), rms(normalized), peak))
        }
        print("PASS: common voice level, quiet/loud equivalence, silence, invalid samples, peak headroom, bundled assets and WAV duration")
    }
}
