import AVFoundation
import Foundation
import Speech

@main struct SpeechRecognitionUpgradeChecks {
    static func main() throws {
        var transcript = SpeechTranscriptAccumulator()
        precondition(transcript.update(text: "오늘 슬퍼", start: 0, end: 1) == "오늘 슬퍼")
        precondition(transcript.update(text: "오늘 슬프지 않아", start: 0, end: 1.2) == "오늘 슬프지 않아",
                     "A revised negation replaces the volatile range instead of duplicating it")
        precondition(transcript.update(text: " 지금은 괜찮아 ", start: 1.2, end: 2) == "오늘 슬프지 않아 지금은 괜찮아")
        precondition(transcript.update(text: "지금은 행복해", start: 1.2, end: 2.2) == "오늘 슬프지 않아 지금은 행복해")
        precondition(transcript.update(text: "오늘 슬프지 않고 지금은 행복해", start: 0, end: 2.2) == "오늘 슬프지 않고 지금은 행복해",
                     "A merged range replaces every overlapping segment")

        var finality = SpeechTranscriptAccumulator()
        _ = finality.update(text: "나 오늘 레이싱 게임에서 꼴찌 해서 슬퍼", start: 0, end: 3)
        precondition(finality.finalizedPrefix.isEmpty, "A stable-looking partial is not a final utterance")
        _ = finality.update(text: "나 오늘 레이싱 게임해서 꼴찌 해서 슬퍼", start: 0, end: 3.1)
        precondition(finality.finalizedPrefix.isEmpty, "Late word corrections must not create a second turn")
        _ = finality.update(text: "나 오늘 레이싱 게임에서 꼴찌해서 슬퍼.", start: 0, end: 3.1, isFinal: true)
        precondition(finality.finalizedPrefix == "나 오늘 레이싱 게임에서 꼴찌해서 슬퍼.")
        _ = finality.update(text: "내일은 다시 해볼래", start: 4, end: 6)
        precondition(finality.finalizedPrefix == "나 오늘 레이싱 게임에서 꼴찌해서 슬퍼.", "Pending continuation stays outside the final prefix")
        _ = finality.update(text: "내일은 다시 해볼래.", start: 4, end: 6, isFinal: true)
        precondition(finality.finalizedPrefix == "나 오늘 레이싱 게임에서 꼴찌해서 슬퍼. 내일은 다시 해볼래.")
        var outOfOrder = SpeechTranscriptAccumulator()
        _ = outOfOrder.update(text: "두 번째", start: 2, end: 3, isFinal: true)
        _ = outOfOrder.update(text: "첫 번째", start: 0, end: 1)
        precondition(outOfOrder.finalizedPrefix.isEmpty, "Do not commit past an unfinished earlier range")

        for channels: AVAudioChannelCount in [1, 2] {
            let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: channels)!
            let original = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
            original.frameLength = 1024
            for channel in 0..<Int(channels) {
                original.floatChannelData![channel].initialize(repeating: Float(channel + 1) / 10, count: 1024)
            }
            // Exercise the actual pre-conversion transport used by the tap.
            // Raw Float32 microphone input must NOT construct AnalyzerInput.
            let captured = CapturedSpeechAudio(copying: original)!
            let copy = captured.buffer
            original.floatChannelData![0][0] = 0.9
            precondition(copy.frameLength == 1024 && copy.format == format)
            precondition(abs(copy.floatChannelData![0][0] - 0.1) < 0.001,
                         "The analyzer must never receive memory reused by the microphone tap")
            if channels == 2 { precondition(abs(copy.floatChannelData![1][0] - 0.2) < 0.001) }
            let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
            let converter = try SpeechPCMConverter(source: format, target: target)
            for _ in 0..<4 {
                let converted = try converter.convert(copy)
                precondition(converted.format == target && converted.frameLength > 0 && converted.frameLength < 400)
                precondition(converted.int16ChannelData != nil)
                // Only the supported mono output crosses the Speech API boundary.
                _ = AnalyzerInput(buffer: converted)
            }
        }
        let emptyFormat = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        let empty = AVAudioPCMBuffer(pcmFormat: emptyFormat, frameCapacity: 1024)!
        precondition(CapturedSpeechAudio(copying: empty) == nil)
        print("PASS: Korean transcript revisions and raw mono/stereo transport before conversion to Speech input")
    }
}
