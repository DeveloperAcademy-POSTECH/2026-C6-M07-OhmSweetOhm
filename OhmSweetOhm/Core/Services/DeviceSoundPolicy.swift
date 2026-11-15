import AudioToolbox
import AVFoundation
import Combine
import UIKit

/// iOS exposes no Ring/Silent switch value for a play-and-record session.
/// Estimate it using completion timing of an inaudible system sound. This is
/// best effort, not a hardware-state API; ambiguous/missing samples stay muted.
@MainActor
final class DeviceSoundPolicy: ObservableObject {
    static let shared = DeviceSoundPolicy()
    @Published private(set) var isMuted = true
    var volume: Float { isMuted ? 0 : 1 }

    private var soundID: SystemSoundID = 0
    private var pollingTask: Task<Void, Never>?
    private var pendingProbe: UUID?
    private var audibleSamples = 0

    private init() {}

    func start() {
        guard pollingTask == nil else { return }
        if soundID == 0 {
            guard let url = Bundle.main.url(forResource: "SilentSwitchProbe", withExtension: "wav"),
                  AudioServicesCreateSystemSoundID(url as CFURL, &soundID) == noErr else { return }
        }
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.probe()
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            }
        }
    }

    func suspend() {
        pollingTask?.cancel()
        pollingTask = nil
        pendingProbe = nil
        audibleSamples = 0
        isMuted = true
    }

    private func probe() {
        guard UIApplication.shared.applicationState == .active else { return }
        // A missing completion must never leave output audible indefinitely.
        if pendingProbe != nil {
            audibleSamples = 0
            isMuted = true
        }
        let token = UUID()
        pendingProbe = token
        let started = ProcessInfo.processInfo.systemUptime
        AudioServicesPlaySystemSoundWithCompletion(soundID) { [weak self] in
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            Task { @MainActor [weak self] in
                guard let self, self.pendingProbe == token else { return }
                self.pendingProbe = nil
                // The bundled probe is 200 ms. Muted system sounds complete
                // immediately. Require two full-duration samples to unmute.
                if (0.16...0.35).contains(elapsed) {
                    self.audibleSamples += 1
                    if self.audibleSamples >= 2 { self.isMuted = false }
                } else {
                    self.audibleSamples = 0
                    self.isMuted = true
                }
            }
        }
    }
}
