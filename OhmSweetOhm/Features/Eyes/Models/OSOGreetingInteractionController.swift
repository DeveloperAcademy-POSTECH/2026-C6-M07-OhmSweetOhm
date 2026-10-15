import Combine
import CoreGraphics
import Foundation

@MainActor
final class OSOGreetingInteractionController: ObservableObject {
    let speech = OSOGreetingSpeechController()
    @Published private(set) var status = "손 흔들기 + 인사말 대기"
    @Published private(set) var fistStatus = "주먹 휘두르기 대기"
    private var rule = OSOGreetingRule()
    private var fistRule = OSOFistGestureRule()
    private var onGreeting: (@MainActor () -> Void)?
    private var onAngry: (@MainActor () -> Void)?

    func start(
        onGreeting: @escaping @MainActor () -> Void,
        onAngry: @escaping @MainActor () -> Void = {}
    ) async {
        stop()
        guard !Task.isCancelled else { return }
        self.onGreeting = onGreeting
        self.onAngry = onAngry
        await speech.start { [weak self] wordTime in
            guard let self else { return }
            if self.rule.receiveGreetingWord(at: wordTime, observedAt: ProcessInfo.processInfo.systemUptime) {
                self.onGreeting?()
            }
            self.updateStatus(at: ProcessInfo.processInfo.systemUptime)
        }
    }

    func receiveHand(_ point: CGPoint?, at time: TimeInterval) {
        guard onGreeting != nil else { return }
        if rule.receiveHand(point, at: time) { onGreeting?() }
        updateStatus(at: time)
    }

    func receiveFist(_ hand: OSOHandTrackingTarget.Candidate?, at time: TimeInterval) {
        guard onAngry != nil else { return }
        if fistRule.receive(hand, at: time) {
            rule.resetHand()
            fistStatus = "주먹 휘두르기 감지 · Angry 실행"
            onAngry?()
        } else {
            let status = hand?.isFist == true ? "주먹 감지 · 움직임 확인 중" : "주먹 휘두르기 대기"
            if fistStatus != status { fistStatus = status }
        }
    }

    func resetHand() {
        rule.resetHand()
        fistRule.resetHand()
        fistStatus = "주먹 휘두르기 대기"
        updateStatus(at: ProcessInfo.processInfo.systemUptime)
    }

    private func updateStatus(at time: TimeInterval) {
        let status = rule.status(at: time)
        if self.status != status { self.status = status }
    }

    func stop() {
        speech.stop()
        rule.reset()
        fistRule.reset()
        onGreeting = nil
        onAngry = nil
        status = "손 흔들기 + 인사말 대기"
        fistStatus = "주먹 휘두르기 대기"
    }
}
