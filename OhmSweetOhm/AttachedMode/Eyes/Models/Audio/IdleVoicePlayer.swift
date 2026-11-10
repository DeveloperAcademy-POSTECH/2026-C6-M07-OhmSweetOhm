// IdleVoicePlayer.swift
// 앱에 포함된 YampacaIdle_yangpa.wav / YampacaIdle_paka.wav를 재생합니다.
// 기존 양파카 울음과 같은 합성 음색의 두 음절 소리입니다. 소리 설정에서 각 파일을 직접 미리 들을 수 있습니다.
// 재생 중과 끝난 뒤 0.2초 동안 기존 setPetVocalizing 경로로 음성 인식을 쉬게 해 자기 목소리에 반응하지 않게 합니다.
// 파일 누락·오디오 준비 실패·재생 실패는 상태로 표시합니다. 완료 콜백이 빠지더라도 마이크 보호를 해제합니다.

import AVFoundation
import Combine

@MainActor
final class IdleVoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isSpeaking = false
    @Published private(set) var status = "Idle 음성 대기"
    @Published private(set) var lastError: String?
    private var player: AVAudioPlayer?
    private var onActivityChanged: (@MainActor (Bool) -> Void)?
    private var completionTask: Task<Void, Never>?

    func speak(_ phrase: IdleVoicePhrase, onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        playResource(phrase.resource, onActivityChanged: onActivityChanged)
    }

    func playResource(_ resource: String, onActivityChanged: @escaping @MainActor (Bool) -> Void) {
        guard !isSpeaking else { return }
        guard let url = Bundle.main.url(forResource: resource, withExtension: "wav") else {
            fail("음원 파일을 찾지 못했어요: \(resource).wav")
            return
        }
        do {
            try LandscapeAudioSession.prepare()
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.volume = 1
            guard player.prepareToPlay() else {
                fail("Idle 음성을 재생할 준비를 하지 못했어요.")
                return
            }
            self.player = player
            self.onActivityChanged = onActivityChanged
            isSpeaking = true
            lastError = nil
            onActivityChanged(true)
            guard player.play() else {
                stop()
                fail("Idle 음성 재생을 시작하지 못했어요.")
                return
            }
            status = "재생 중 · \(resource)"
            completionTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(player.duration + 0.7)) } catch { return }
                guard let self, self.player === player else { return }
                self.stop()
            }
        } catch {
            stop()
            fail("Idle 음성 재생 실패: \(error.localizedDescription)")
        }
    }

    func updateWaitingStatus(_ message: String) {
        guard !isSpeaking, lastError == nil, status != message else { return }
        status = message
    }

    func stop() {
        completionTask?.cancel()
        completionTask = nil
        player?.stop()
        player = nil
        if isSpeaking { status = "Idle 음성 재생 완료/중지" }
        isSpeaking = false
        let callback = onActivityChanged
        onActivityChanged = nil
        callback?(false)
    }

    private func fail(_ message: String) {
        lastError = message
        status = message
    }

    private func finish(_ playerID: ObjectIdentifier, succeeded: Bool) {
        guard let player, ObjectIdentifier(player) == playerID else { return }
        if !succeeded { fail("Idle 음성 재생이 중단됐어요.") }
        completionTask?.cancel()
        completionTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            guard let self, self.player === player else { return }
            self.stop()
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let playerID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finish(playerID, succeeded: flag) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let playerID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finish(playerID, succeeded: false) }
    }
}
