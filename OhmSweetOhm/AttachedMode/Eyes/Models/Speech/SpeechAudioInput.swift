import AVFoundation
import Foundation
import Speech

/// The microphone tap survives brief pet cues. Only the current recognition
/// request receives buffers; speaker audio never reaches recognition or VAD.
nonisolated final class SpeechAudioInput: @unchecked Sendable {
    private let lock = NSLock()
    private var suppressed = false
    private var target: (append: @Sendable (AVAudioPCMBuffer) -> Void, generation: Int)?

    func route(to request: SFSpeechAudioBufferRecognitionRequest, generation: Int) {
        route(generation: generation) { request.append($0) }
    }

    func route(generation: Int, append: @escaping @Sendable (AVAudioPCMBuffer) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        target = (append, generation)
    }

    static func copyBuffer(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return nil }
        copy.frameLength = buffer.frameLength
        let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: buffer.audioBufferList))
        let destination = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for index in source.indices {
            guard let from = source[index].mData, let to = destination[index].mData else { return nil }
            memcpy(to, from, Int(source[index].mDataByteSize))
        }
        return copy
    }

    /// Short voiced acknowledgements pause delivery without discarding the
    /// recognition task, current transcript, or pending emotion inference.
    func setSuppressed(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        suppressed = value
    }

    func mute() {
        lock.lock()
        defer { lock.unlock() }
        target = nil
    }

    func append(_ buffer: AVAudioPCMBuffer) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard !suppressed, let target else { return nil }
        target.append(buffer)
        return target.generation
    }
}
