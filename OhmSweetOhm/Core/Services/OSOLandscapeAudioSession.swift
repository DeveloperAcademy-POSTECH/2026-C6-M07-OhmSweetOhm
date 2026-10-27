import AVFoundation

/// Shared by landscape speech recognition and pet playback so neither restores
/// a quiet receiver route when it reactivates the recording session.
@MainActor
enum OSOLandscapeAudioSession {
    static func prepare() throws {
        let session = AVAudioSession.sharedInstance()
        let required: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .mixWithOthers]
        if session.category != .playAndRecord || session.mode != .measurement
            || !session.categoryOptions.isSuperset(of: required) {
            let options = session.category == .playAndRecord
                ? session.categoryOptions.union(required) : required
            try session.setCategory(.playAndRecord, mode: .measurement, options: options)
        }
        try session.setActive(true)
        try protectSpeakerOutput()
    }

    static func protectSpeakerOutput() throws {
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playAndRecord else { return }
        let outputs = session.currentRoute.outputs
        // Never replace an external speaker, headphones, Bluetooth, or AirPlay.
        guard !outputs.isEmpty,
              outputs.allSatisfy({ $0.portType == .builtInReceiver || $0.portType == .builtInSpeaker }),
              outputs.contains(where: { $0.portType == .builtInReceiver }) else { return }
        try session.overrideOutputAudioPort(.speaker)
    }
}
