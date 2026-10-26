import AVFoundation
import Combine

/// Only one farm action speaks at a time; frame updates never restart a clip.
@MainActor
final class OSOFarmSoundPlayer: ObservableObject {
    private var cue = OSOFarmSoundCue.silent
    private var player: AVAudioPlayer?
    private var repetition: Task<Void, Never>?

    func update(_ next: OSOFarmSoundCue) {
        guard next != cue else { return }
        stop()
        cue = next
        guard let resource = next.resource else { return }
        do {
            guard let url = Bundle.main.url(forResource: resource, withExtension: "wav") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let session = AVAudioSession.sharedInstance()
            // Home has no microphone capture; keep the original ambient/mix behavior.
            try session.setCategory(.ambient, mode: .default, options: .mixWithOthers)
            try session.setActive(true)
            let audio = try AVAudioPlayer(contentsOf: url)
            audio.volume = next.volume
            audio.numberOfLoops = next == .eating ? -1 : 0
            audio.prepareToPlay()
            player = audio
            guard audio.play() else { stop(); return }
            if next == .sleeping {
                repetition = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(2.2)) } catch { return }
                        guard let self, self.cue == .sleeping else { return }
                        self.player?.currentTime = 0
                        self.player?.play()
                    }
                }
            }
            #if DEBUG
            print("[FarmAudio] \(next): \(resource)")
            #endif
        } catch {
            stop()
            #if DEBUG
            print("농장 효과음 재생 실패: \(error)")
            #endif
        }
    }

    func stop() {
        repetition?.cancel()
        repetition = nil
        player?.stop()
        player = nil
        cue = .silent
    }
}
