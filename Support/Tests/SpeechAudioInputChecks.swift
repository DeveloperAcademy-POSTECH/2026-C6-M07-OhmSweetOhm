import AVFoundation
import Speech

@main
struct SpeechAudioInputChecks {
    static func main() {
        let input = SpeechAudioInput()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
        buffer.frameLength = 1024
        buffer.floatChannelData![0].initialize(repeating: 0, count: 1024)
        precondition(input.append(buffer) == nil)
        let first = SFSpeechAudioBufferRecognitionRequest()
        input.route(to: first, generation: 1)
        precondition(input.append(buffer) == 1)
        input.setSuppressed(true)
        precondition(input.append(buffer) == nil)
        input.setSuppressed(false)
        precondition(input.append(buffer) == 1, "Acknowledgement playback must preserve the current recognition generation")
        // A cue mutes the tap before cancellation. No buffer reaches the old
        // request during playback, although the capture engine remains running.
        input.mute()
        first.endAudio()
        for _ in 0..<100 { precondition(input.append(buffer) == nil) }
        let second = SFSpeechAudioBufferRecognitionRequest()
        input.route(to: second, generation: 2)
        precondition(input.append(buffer) == 2)
        input.mute()
        second.endAudio()
        precondition(input.append(buffer) == nil)
        print("PASS: retained microphone routes only to the current recognition generation and excludes pet audio")
    }
}
