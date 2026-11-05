import AVFoundation
import Foundation
import Speech

/// The microphone tap survives brief pet cues. Only the current recognition
/// request receives buffers; speaker audio never reaches recognition or VAD.
nonisolated final class SpeechAudioInput: @unchecked Sendable {
    private let lock = NSLock()
    private var target: (request: SFSpeechAudioBufferRecognitionRequest, generation: Int)?

    func route(to request: SFSpeechAudioBufferRecognitionRequest, generation: Int) {
        lock.lock()
        defer { lock.unlock() }
        target = (request, generation)
    }

    func mute() {
        lock.lock()
        defer { lock.unlock() }
        target = nil
    }

    func append(_ buffer: AVAudioPCMBuffer) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard let target else { return nil }
        target.request.append(buffer)
        return target.generation
    }
}
