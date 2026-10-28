import AVFoundation
import Foundation

@main
struct EmotionVoiceChecks {
    static func main() throws {
        try checkListeningCue()
        precondition(abs(OSOVoiceLevel.gain(rms: 0.05, peak: 0.08, correctionDB: 0, boostDB: 0) - 8) < 0.0001)
        precondition(OSOVoiceLevel.correctedDB(current: 0, measuredDBA: 72.5) == -10)
        precondition(OSOVoiceLevel.correctedDB(current: -10, measuredDBA: 57.5) == -5)
        precondition(OSOVoiceLevel.correctedDB(current: 0, measuredDBA: 20) == 24)
        precondition(OSOVoiceLevel.gain(rms: 0, peak: 0, correctionDB: 0) == 0)
        precondition(OSOVoiceLevel.gain(rms: 0.1, peak: 0.5, correctionDB: .nan) == 0)
        precondition(OSOVoiceLevel.gain(rms: 0.1, peak: 0.5, correctionDB: 24) == OSOVoiceLevel.requestedGain(rms: 0.1, correctionDB: 24))
        // Existing +20dB setting gains another +20dB, with no peak attenuation.
        let quietGain = OSOVoiceLevel.gain(rms: 0.05, peak: 0.08, correctionDB: -24, boostDB: 0)
        let boostedQuietGain = OSOVoiceLevel.gain(rms: 0.05, peak: 0.08, correctionDB: -24)
        precondition(abs(20 * log10(boostedQuietGain / quietGain) - 40) < 0.000001)
        let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
        let directory = root.appendingPathComponent("OhmSweetOhm/Resources/Audio")
        try checkFarmGain(in: directory)
        var resources = Set<String>()
        var signatures = Set<Data>()
        for emotion in OSOEmotion.allCases {
            for variant in 0 ..< OSOEmotionVoiceCue.variantCount {
                guard let cue = OSOEmotionVoiceCue(emotion, variant: variant) else {
                    precondition(emotion == .idle, "Every non-neutral expression needs a vocal cue")
                    continue
                }
                precondition(resources.insert(cue.resource).inserted, "Emotions/takes need distinct resources")
                precondition(cue.volume > 0 && cue.volume <= 1)
                let url = directory.appendingPathComponent(cue.resource + ".wav")
                let data = try Data(contentsOf: url)
                precondition(signatures.insert(data).inserted, "Each take must contain different audio")
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                precondition(format.channelCount == 1 && format.sampleRate == 44100)
                let duration = Double(file.length) / format.sampleRate
                precondition(duration >= 0.2 && duration <= 0.72, "Soft reactions must stay short")
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))!
                try file.read(into: buffer)
                let samples = buffer.floatChannelData![0]
                let count = Int(buffer.frameLength)
                var peak: Float = 0
                var energy = 0.0
                var mean = 0.0
                var maxStep: Float = 0
                for i in 0 ..< count {
                    let x = samples[i]
                    precondition(x.isFinite)
                    peak = max(peak, abs(x))
                    energy += Double(x * x)
                    mean += Double(x)
                    if i > 0 { maxStep = max(maxStep, abs(x - samples[i - 1])) }
                }
                let rms = sqrt(energy / Double(count))
                precondition(peak <= 0.30 && peak > 0.08, "Soft peaks, without shouting or silent assets")
                precondition(rms > 0.05 && rms <= 0.095, "Quiet conversational level")
                precondition(abs(mean / Double(count)) < 0.001, "No DC offset")
                precondition(abs(samples[0]) < 0.0001 && abs(samples[count - 1]) < 0.0001, "Click-free edges")
                precondition(maxStep < 0.05, "No sharp discontinuities or harsh attacks")
                let fade = min(count / 2, Int(format.sampleRate * 0.025))
                let faded = (0..<count).map { index -> Double in
                    var value = Double(samples[index])
                    if index < fade { value *= Double(index) / Double(max(1, fade)) }
                    if index >= count - fade { value *= Double(count - 1 - index) / Double(max(1, fade)) }
                    return value
                }
                let fadedRMS = sqrt(faded.reduce(0) { $0 + $1 * $1 } / Double(count))
                let fadedPeak = faded.map { abs($0) }.max()!
                let normalizedGain = OSOVoiceLevel.gain(rms: fadedRMS, peak: fadedPeak, correctionDB: 0, boostDB: 0)
                let outputRMS = fadedRMS * normalizedGain
                precondition(outputRMS >= 0.35 && outputRMS <= OSOVoiceLevel.referenceRMS + 0.00001,
                             "Every cue must retain audible output instead of regressing to RMS 0.1")
                precondition(20 * log10(outputRMS / 0.1) >= 10.8,
                             "All voices must gain at least 10.8 dB over the accidentally quiet reference")
                precondition(normalizedGain.isFinite && normalizedGain > 0)
                let reduced = OSOVoiceLevel.gain(rms: fadedRMS, peak: fadedPeak, correctionDB: -6, boostDB: 0)
                precondition(abs(fadedRMS * reduced - OSOVoiceLevel.referenceRMS * pow(10, -6.0 / 20)) < 0.00001)
                let boostedGain = OSOVoiceLevel.gain(rms: fadedRMS, peak: fadedPeak, correctionDB: 0)
                let requestedGain = OSOVoiceLevel.requestedGain(rms: fadedRMS, correctionDB: 0)
                precondition(abs(requestedGain / (OSOVoiceLevel.referenceRMS / fadedRMS) - pow(10, 40.0 / 20)) < 0.000001)
                precondition(boostedGain >= normalizedGain)
                precondition(boostedGain == requestedGain, "No application peak ceiling")
                precondition(fadedPeak * boostedGain > 1, "Over-full-scale float samples remain available to the output device")
                let actualBoostDB = 20 * log10(boostedGain / normalizedGain)
                print("boost request +40 dB; actual \(String(format: "%.2f", actualBoostDB)) dB (no app limiter)")
                print("\(cue.resource): \(String(format: "%.2f", duration))s, peak \(String(format: "%.2f", peak)), RMS \(String(format: "%.3f", rms))")
            }
        }
        precondition(resources.count == 22)
        print("PASS: 11 emotional voices × 2 distinct takes; neutral silence, valid PCM, duration, headroom, level, DC, edge fades, continuity, normalized RMS, calibration math and unrestricted float gain (not acoustic SPL)")
    }

    static func checkListeningCue() throws {
        let samples = OSOListeningVoiceCue.samples(boostDB: 0)
        precondition(samples.count == 9702 && samples.allSatisfy(\.isFinite))
        precondition(abs(samples.first!) < 0.00001 && abs(samples.last!) < 0.00001)
        let rms = sqrt(samples.reduce(0.0) { $0 + Double($1 * $1) } / Double(samples.count))
        precondition(abs(rms - 0.48) < 0.0001, "Louder starting level, without claiming acoustic dBA")
        precondition(abs(samples.reduce(0, +) / Float(samples.count)) < 0.00001)
        let boosted = OSOListeningVoiceCue.samples(correctionDB: 24)
        precondition(boosted.allSatisfy(\.isFinite) && boosted.map(abs).max()! > 1, "Float samples retain over-full-scale gain without wrapping")
        func rmsOf(_ values: [Float]) -> Double {
            sqrt(values.reduce(0.0) { $0 + Double($1 * $1) } / Double(values.count))
        }
        let quiet = rmsOf(OSOListeningVoiceCue.samples(correctionDB: -24, boostDB: 0))
        let quietBoosted = rmsOf(OSOListeningVoiceCue.samples(correctionDB: -24))
        precondition(abs(20 * log10(quietBoosted / quiet) - 20) < 0.0001,
                     "Apply the cumulative +20dB in float PCM")
        let actualBoost = 20 * log10(rmsOf(OSOListeningVoiceCue.samples()) / rms)
        precondition(abs(actualBoost - 20) < 0.0001)
        print(String(format: "Listening cue +20dB requested; default actual %.2fdB (no app limiter)", actualBoost))
        precondition(OSOListeningVoiceCue.correctedDB(current: 0, measuredDBA: 45) == 10)
        precondition(OSOListeningVoiceCue.correctedDB(current: 0, measuredDBA: 65) == -10)
        precondition(OSOListeningVoiceCue.samples(correctionDB: .nan).isEmpty)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("oso-listening-feedback.wav")
        try OSOListeningVoiceCue.waveData().write(to: url)
        let file = try AVAudioFile(forReading: url)
        precondition(file.processingFormat.channelCount == 1 && file.processingFormat.sampleRate == 44_100)
        let decoded = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: decoded)
        let decodedSamples = Array(UnsafeBufferPointer(start: decoded.floatChannelData![0], count: Int(decoded.frameLength)))
        precondition(decodedSamples.map(abs).max()! > 1, "WAV serialization must not restore a peak cap or wrap to Int16")
        precondition(abs(20 * log10(rmsOf(decodedSamples) / rms) - 20) < 0.0001)
        let stereo = OSOAudioPCM.waveData(samples: [2, -2, 1.5, -1.5], sampleRate: 44_100, channels: 2)
        precondition(stereo.count == 58 + 4 * 4, "Stereo float WAV preserves both channels and its fact chunk")
        precondition(abs(Double(file.length) / 44_100 - 0.22) < 0.0001, "Playable short PCM with a correct WAV header")
    }

    static func checkFarmGain(in directory: URL) throws {
        func rms(_ samples: [Float]) -> Double {
            sqrt(samples.reduce(0) { $0 + Double($1 * $1) } / Double(samples.count))
        }
        for resource in ["YampacaSnackEating", "YampacaPettingHappy", "YampacaNeckCreak", "YampacaVoice_closed-down-slow_1"] {
            let file = try AVAudioFile(forReading: directory.appendingPathComponent(resource + ".wav"))
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            let original = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            let amplified = original.map { $0 * OSOAudioPCM.additionalGain }
            let output = FileManager.default.temporaryDirectory.appendingPathComponent(resource + "-gain-check.wav")
            try OSOAudioPCM.waveData(samples: amplified, sampleRate: buffer.format.sampleRate, channels: 1).write(to: output)
            let decoded = try AVAudioFile(forReading: output)
            let result = AVAudioPCMBuffer(pcmFormat: decoded.processingFormat, frameCapacity: AVAudioFrameCount(decoded.length))!
            try decoded.read(into: result)
            let values = Array(UnsafeBufferPointer(start: result.floatChannelData![0], count: Int(result.frameLength)))
            precondition(values.count == original.count && decoded.length == file.length,
                         "Float WAV must preserve the whole clip, including trailing silence")
            precondition(abs(20 * log10(rms(values) / rms(original)) - 20) < 0.0001,
                         "Every farm effect receives the cumulative +20dB before device output")
        }
    }
}
