// EmotionVoiceCue.swift
// 감정별 음성 파일 선택, 반복 재생 간격과 오디오 샘플 계산을 정의합니다.
// 같은 감정의 소리를 너무 자주 반복하지 않으며 두 가지 음성 파일을 번갈아 사용합니다.
// 감정 음성·먹는 소리·Idle 호출·경청 확인음을 같은 디지털 기준으로 정규화합니다.

import Foundation

/// Original short vocal performances; WAVs are generated offline, never stretched
/// at playback. Two takes alternate so repeated interaction feels less mechanical.
nonisolated struct EmotionVoiceCue {
    static let variantCount = 2
    let resource: String
    let volume: Float

    init?(_ emotion: Emotion, variant: Int, intensity: Float = 1) {
        // Returning to neutral is silent, rather than another searching cry.
        guard emotion != .idle else { return nil }
        let take = abs(variant % Self.variantCount) + 1
        resource = "YampacaVoice_\(emotion.modelName)_\(take)"
        let base: Float
        switch emotion {
        case .angry, .surprised: base = 0.56
        case .disappointed, .closedDownFast, .closedDownSlow, .closedUp: base = 0.48
        default: base = 0.62
        }
        volume = base * 1.5 * min(max(intensity, 0), 1)
    }
}

/// Visual reactions remain available when a repeated vocalization is suppressed.
nonisolated struct VocalizationPolicy {
    private var lastEmotionAt: [Emotion: TimeInterval] = [:]
    private var nextTake: [Emotion: Int] = [:]

    func cue(for emotion: Emotion, at time: TimeInterval, speechIsActive: Bool, synchronized: Bool = false) -> EmotionVoiceCue? {
        guard time.isFinite, !speechIsActive, emotion != .idle else { return nil }
        // Debounce duplicate events, without silencing a new emotion or the next response.
        if !synchronized, let last = lastEmotionAt[emotion], time - last < 0.8 { return nil }
        var intensity: Float = 1
        if let lastPlayed = lastEmotionAt[emotion] {
            if time - lastPlayed < 25 {
                intensity = 0.72
            }
        }
        let variant = nextTake[emotion, default: 0]
        return EmotionVoiceCue(emotion, variant: variant, intensity: intensity)
    }

    mutating func didPlay(_ emotion: Emotion, at time: TimeInterval) {
        lastEmotionAt[emotion] = time
        nextTake[emotion] = (nextTake[emotion, default: 0] + 1) % EmotionVoiceCue.variantCount
    }
}

/// Digital reference levels are not acoustic dBA. Physical SPL needs calibration.
nonisolated enum VoiceLevel {
    static let targetDBA = 62.5
    static let referenceDistanceCM = 50
    // One moderate digital level for emotion voices, idle calls and eating.
    static let referenceRMS = 0.18
    static let peakCeiling = 0.85
    static let outputBoostDB = 0.0

    static func requestedGain(rms: Double, correctionDB: Double, boostDB: Double = outputBoostDB) -> Double {
        guard rms.isFinite, correctionDB.isFinite, boostDB.isFinite, rms > 0 else { return 0 }
        let correction = min(max(correctionDB, -24), 24)
        return referenceRMS / rms * pow(10, (correction + boostDB) / 20)
    }

    static func gain(rms: Double, peak: Double, correctionDB: Double, boostDB: Double = outputBoostDB) -> Double {
        guard peak.isFinite, peak > 0 else { return 0 }
        return min(requestedGain(rms: rms, correctionDB: correctionDB, boostDB: boostDB), peakCeiling / peak)
    }

    static func normalizedSamples(_ source: [Float], correctionDB: Double = 0) -> [Float] {
        guard !source.isEmpty, source.allSatisfy(\.isFinite) else { return [] }
        let rms = sqrt(source.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(source.count))
        let peak = Double(source.map { abs($0) }.max() ?? 0)
        let adjustment = Float(gain(rms: rms, peak: peak, correctionDB: correctionDB))
        return source.map { $0 * adjustment }
    }

    static func correctedDB(current: Double, measuredDBA: Double) -> Double {
        min(max(current + targetDBA - measuredDBA, -24), 24)
    }
}

/// A nonverbal acknowledgement, not an emotion judgement or a spoken word.
/// Digital amplitude is only a starting level; 50cm SPL requires a sound meter.
nonisolated enum ListeningVoiceCue {
    static let resource = "YampacaListening_acknowledgement"

    /// File-based acknowledgement keeps its gentle source level; no emotion boost.
    static func acknowledgementSamples(_ source: [Float], correctionDB: Double) -> [Float] {
        guard correctionDB.isFinite else { return [] }
        return VoiceLevel.normalizedSamples(source, correctionDB: correctionDB)
    }

    // Previous synthesized tone is retained for existing PCM regression checks.
    static let duration = 0.22
    static let sampleRate = 44_100.0
    static let targetDBA = 55.0
    static let targetRange = 50.0...60.0
    static let referenceRMS = 0.48
    static let outputBoostDB = AudioPCM.additionalBoostDB

    static func correctedDB(current: Double, measuredDBA: Double) -> Double {
        min(max(current + targetDBA - measuredDBA, -24), 24)
    }

    static func samples(correctionDB: Double = 0, boostDB: Double = outputBoostDB) -> [Float] {
        guard correctionDB.isFinite, boostDB.isFinite else { return [] }
        let count = Int(duration * sampleRate)
        var phase = 0.0
        var values = (0..<count).map { index -> Double in
            let t = Double(index) / Double(count - 1)
            // Keep energy in the phone speaker's midrange rather than bass.
            // Rounded 15ms attack/40ms release with a sustained audible center.
            phase += 2 * .pi * (700 + 140 * t) / sampleRate
            let attack = min(Double(index) / (sampleRate * 0.015), 1)
            let release = min(Double(count - 1 - index) / (sampleRate * 0.04), 1)
            let envelope = pow(sin(.pi / 2 * attack), 2) * pow(sin(.pi / 2 * release), 2)
            return envelope * (sin(phase) + 0.22 * sin(2 * phase) + 0.08 * sin(3 * phase))
        }
        let mean = values.reduce(0, +) / Double(count)
        // Remove DC without changing the zero-valued ends.
        let envelopeSum = (0..<count).reduce(0.0) { $0 + pow(sin(.pi * Double($1) / Double(count - 1)), 2) }
        for index in values.indices {
            values[index] -= mean * Double(count) / envelopeSum * pow(sin(.pi * Double(index) / Double(count - 1)), 2)
        }
        let rms = sqrt(values.reduce(0) { $0 + $1 * $1 } / Double(count))
        let requested = referenceRMS / max(rms, 0.000001) * pow(10, (min(max(correctionDB, -24), 24) + boostDB) / 20)
        return values.map { Float($0 * requested) }
    }

    static func waveData(correctionDB: Double = 0) -> Data {
        AudioPCM.waveData(samples: samples(correctionDB: correctionDB), sampleRate: sampleRate, channels: 1)
    }
}

/// Float PCM keeps the requested gain, including values above full scale.
/// There is no app-level peak normalization or limiter. The output device may clip.
nonisolated enum AudioPCM {
    // 사운드 조절
    static let additionalBoostDB = 23.0
    static var additionalGain: Float { Float(pow(10, additionalBoostDB / 20)) }

    static func waveData(samples: [Float], sampleRate: Double, channels: Int) -> Data {
        guard sampleRate.isFinite, sampleRate > 0, sampleRate <= 384_000,
              channels > 0, channels <= 32, samples.count <= Int((UInt32.max - 50) / 4),
              samples.count % channels == 0, samples.allSatisfy(\.isFinite) else { return Data() }
        var data = Data()
        func ascii(_ value: String) { data.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func u32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 4)
        ascii("RIFF"); u32(50 + bytes); ascii("WAVEfmt "); u32(18)
        u16(3); u16(UInt16(channels)); u32(UInt32(sampleRate)); u32(UInt32(sampleRate) * UInt32(channels) * 4)
        u16(UInt16(channels * 4)); u16(32); u16(0)
        ascii("fact"); u32(4); u32(UInt32(samples.count / channels))
        ascii("data"); u32(bytes)
        for sample in samples { u32(sample.bitPattern) }
        return data
    }
}
